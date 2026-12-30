import { readdir, readFile } from 'node:fs/promises';
import pg from 'pg';

const env = (k: string) => process.env[k] ?? (() => { throw new Error(`${k} is not set`); })();
const db = new pg.Client({ connectionString: env('DATABASE_OWNER_URL') });
await db.connect();
try {
  // The app role obeys row-level security. Only the background worker bypasses it.
  for (const [role, key, extra] of [
    ['memora_app', 'DB_APP_PASSWORD', 'nobypassrls'],
    ['memora_worker', 'DB_WORKER_PASSWORD', 'bypassrls'],
  ] as const) {
    const { rowCount } = await db.query('select 1 from pg_roles where rolname = $1', [role]);
    await db.query(`${rowCount ? 'alter' : 'create'} role ${role} login ${extra} password ${db.escapeLiteral(env(key))}`);
  }
  await db.query('create table if not exists schema_migrations (name text primary key, applied_at timestamptz default now())');
  const dir = new URL('../migrations/', import.meta.url);
  for (const name of (await readdir(dir)).filter((f) => f.endsWith('.sql')).sort()) {
    const { rowCount } = await db.query('select 1 from schema_migrations where name = $1', [name]);
    if (rowCount) continue;
    await db.query('begin');
    try {
      await db.query(await readFile(new URL(name, dir), 'utf8'));
      await db.query('insert into schema_migrations (name) values ($1)', [name]);
      await db.query('commit');
      console.log('applied', name);
    } catch (e) { await db.query('rollback'); throw e; }
  }
} finally { await db.end(); }
