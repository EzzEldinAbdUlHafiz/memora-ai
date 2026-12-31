import argparse
import logging
import secrets
from pathlib import Path

ENV_TEMPLATE = """\
# Created by `memora init`. Keep this file private.
MEMORA_POSTGRES_PASSWORD={admin}
MEMORA_ADMIN_DATABASE_URL=postgresql://postgres:{admin}@127.0.0.1:5440/memora
MEMORA_APP_DB_PASSWORD={app}
MEMORA_DATABASE_URL=postgresql://memora_app:{app}@127.0.0.1:5440/memora

# OAuth client IDs of the phone app, as JSON lists. Empty means switched off.
MEMORA_GOOGLE_CLIENT_IDS=[]
MEMORA_APPLE_CLIENT_IDS=[]

# Signs anyone in by email, without a password. Never switch this on for a public server.
MEMORA_DEV_LOGIN=false
"""


def init() -> None:
    path = Path(".env")
    if path.exists():
        raise SystemExit(".env already exists; nothing was changed.")
    path.write_text(ENV_TEMPLATE.format(admin=secrets.token_hex(24), app=secrets.token_hex(24)))
    print("Wrote .env with new random passwords.")


def main() -> None:
    parser = argparse.ArgumentParser(prog="memora")
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("init", help="create .env with random passwords")
    commands.add_parser("migrate", help="create or update the database")
    commands.add_parser("speech", help="run the QwenCleo-ASR engine")
    commands.add_parser("worker", help="run the transcription worker")
    api = commands.add_parser("api", help="run the HTTP API")
    api.add_argument("--host", default="127.0.0.1")
    api.add_argument("--port", type=int, default=8000)
    public = commands.add_parser(
        "mcp-public", help="run only the MCP server and its sign-in, to put behind a tunnel"
    )
    public.add_argument("--port", type=int, default=8001)
    token = commands.add_parser(
        "mcp-token", help="print a new assistant (MCP) token for the account with this email"
    )
    token.add_argument("email")
    args = parser.parse_args()

    logging.basicConfig(
        level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s"
    )
    logging.getLogger("httpx").setLevel(logging.WARNING)
    if args.command == "init":
        return init()

    from .config import settings

    if args.command == "migrate":
        from .migrate import migrate

        print("Applied:", ", ".join(migrate()) or "nothing new")
    elif args.command == "speech":
        from .speech.engine import run_server

        raise SystemExit(run_server(settings()))
    elif args.command == "worker":
        from .jobs import run_worker

        run_worker()
    elif args.command == "mcp-token":
        from . import auth, passwords

        if account := passwords.account(args.email.strip().lower()):
            print(auth.new_token(account["id"], "mcp"))
            return
        if not settings().dev_login:
            raise SystemExit("There is no account with this email. Create one in the app first.")
        print(auth.sign_in(f"dev|{args.email}", args.email, kind="mcp"))
    elif args.command == "mcp-public":
        import uvicorn

        from .api import create_public_app

        uvicorn.run(
            create_public_app(),
            host="127.0.0.1",
            port=args.port,
            proxy_headers=True,
            forwarded_allow_ips="127.0.0.1",
        )
    elif args.command == "api":
        import uvicorn

        from .api import create_app

        if settings().dev_login and args.host not in ("127.0.0.1", "localhost", "::1"):
            raise SystemExit("MEMORA_DEV_LOGIN must be false when the API is reachable by others.")
        uvicorn.run(create_app(), host=args.host, port=args.port)


if __name__ == "__main__":
    main()
