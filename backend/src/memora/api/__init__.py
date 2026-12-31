"""HTTP API for the phone app. Interactive description at /docs.

One module per area: account, sessions (recordings and their audio), folders, tasks, search,
team (sharing, webhook, digests).
`schemas` holds what is sent and received.
"""

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from ..assistants import mcp, oauth
from ..config import settings
from ..db import as_nobody
from . import account, folders, search, sessions, tasks, team


def health() -> dict[str, str]:
    with as_nobody() as conn:
        conn.execute("SELECT 1")
    return {"status": "ok"}


def create_app() -> FastAPI:
    app = FastAPI(title="MEMORA API", version="0.1.0")
    app.add_middleware(
        CORSMiddleware,
        allow_origins=settings().cors_origins,
        allow_methods=["*"],
        allow_headers=["Authorization", "Content-Type"],
    )
    app.get("/health")(health)
    if settings().dev_login:  # before the other sign-in routes, which would also match this path
        app.post("/v1/auth/dev")(account.dev_sign_in)
    for area in (account, sessions, folders, tasks, search, team):
        app.include_router(area.router)
    app.include_router(mcp.router)
    app.include_router(oauth.router)
    return app


def create_public_app() -> FastAPI:
    """Only what an assistant on the internet needs: its sign-in and the MCP server.

    The phone app's API, and above all the test sign-in, are not part of it.
    """
    app = FastAPI(title="MEMORA for assistants", docs_url=None, redoc_url=None, openapi_url=None)
    app.include_router(mcp.router)
    app.include_router(oauth.router)
    return app
