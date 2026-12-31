"""Creates the roles and applies any migration files that have not run yet."""

from importlib.resources import files

import psycopg
from procrastinate import App, SyncPsycopgConnector
from psycopg import sql

from .config import settings

ROLES = """
DO $$ BEGIN
  IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'memora_owner') THEN CREATE ROLE memora_owner NOLOGIN; END IF;
  IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'memora_app') THEN CREATE ROLE memora_app LOGIN NOBYPASSRLS; END IF;
  -- Read-only role for the MCP server. It gets a login when that server is built.
  IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'memora_mcp') THEN CREATE ROLE memora_mcp NOLOGIN NOBYPASSRLS; END IF;
END $$;
CREATE TABLE IF NOT EXISTS public.schema_migrations (
  name text PRIMARY KEY, applied_at timestamptz NOT NULL DEFAULT now());
"""


def migrate() -> list[str]:
    config = settings()
    applied = []
    with psycopg.connect(config.admin_database_url) as conn:
        conn.execute("SELECT pg_advisory_xact_lock(7236001)")
        conn.execute("CREATE EXTENSION IF NOT EXISTS pg_trgm")
        conn.execute(ROLES)
        conn.execute(
            sql.SQL("ALTER ROLE memora_app PASSWORD {}").format(sql.Literal(config.app_db_password))
        )
        conn.execute(
            sql.SQL("GRANT CREATE ON DATABASE {} TO memora_owner").format(
                sql.Identifier(conn.info.dbname)
            )
        )
        conn.execute("CREATE SCHEMA IF NOT EXISTS jobs AUTHORIZATION memora_app")
        done = {row[0] for row in conn.execute("SELECT name FROM public.schema_migrations")}
        for file in sorted(files("memora.migrations").iterdir(), key=lambda f: f.name):
            if not file.name.endswith(".sql") or file.name in done:
                continue
            conn.execute("SET LOCAL ROLE memora_owner")
            conn.execute(file.read_text(encoding="utf-8"))
            conn.execute("RESET ROLE")
            conn.execute("INSERT INTO public.schema_migrations (name) VALUES (%s)", [file.name])
            applied.append(file.name)
        jobs_exist = conn.execute("SELECT to_regclass('jobs.procrastinate_jobs')").fetchone()[0]
    if not jobs_exist:
        connector = SyncPsycopgConnector(
            conninfo=config.database_url, kwargs={"options": "-c search_path=jobs"}
        )
        with App(connector=connector).open() as app:
            app.schema_manager.apply_schema()
        applied.append("job queue")
    return applied
