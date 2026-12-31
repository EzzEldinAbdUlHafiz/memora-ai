"""Sign-in for assistants that connect over the internet, such as claude.ai.

The smallest OAuth 2.1 that MCP clients need: they register themselves, send the user to
/authorize, and swap the code they get back for a token. The user proves who they are by typing a
one-time code from the MEMORA app. Pending sign-ins live in memory for a few minutes.
"""

import base64
import hashlib
import html
import json
import secrets
import time
from urllib.parse import parse_qs, urlencode, urlsplit
from uuid import UUID

from fastapi import APIRouter, Request, Response
from fastapi.responses import HTMLResponse, JSONResponse, RedirectResponse

from .. import auth
from ..config import settings

CLAUDE_CALLBACKS = {
    "https://claude.ai/api/mcp/auth_callback",
    "https://claude.com/api/mcp/auth_callback",
}
PENDING_SECONDS = 300
pending: dict[str, tuple[UUID, str, str, str, float]] = {}  # code -> user, client, redirect, ...

router = APIRouter()


def allowed(redirect_uri: str) -> bool:
    """Only Claude's own callback pages, or a program on the user's own computer."""
    url = urlsplit(redirect_uri)
    return redirect_uri in CLAUDE_CALLBACKS or (
        url.scheme == "http" and url.hostname in ("localhost", "127.0.0.1")
    )


@router.get("/.well-known/oauth-protected-resource")
@router.get("/.well-known/oauth-protected-resource/mcp")
def resource(request: Request) -> dict:
    base = auth.public_base(request)
    return {"resource": f"{base}/mcp", "authorization_servers": [base]}


@router.get("/.well-known/oauth-authorization-server")
def server(request: Request) -> dict:
    base = auth.public_base(request)
    return {
        "issuer": base,
        "authorization_endpoint": f"{base}/authorize",
        "token_endpoint": f"{base}/token",
        "registration_endpoint": f"{base}/register",
        "response_types_supported": ["code"],
        "grant_types_supported": ["authorization_code"],
        "code_challenge_methods_supported": ["S256"],
        "token_endpoint_auth_methods_supported": ["none"],
    }


@router.post("/register")
async def register(request: Request) -> JSONResponse:
    """Clients are not stored: what protects the user is the fixed list of callback pages."""
    try:
        asked = json.loads(await request.body())
        uris = asked["redirect_uris"]
        if not uris or not all(isinstance(u, str) and allowed(u) for u in uris):
            raise ValueError
    except (ValueError, KeyError, TypeError):
        return JSONResponse({"error": "invalid_redirect_uri"}, 400)
    return JSONResponse(
        {
            "client_id": secrets.token_urlsafe(16),
            "client_name": str(asked.get("client_name", ""))[:100],
            "redirect_uris": uris,
            "grant_types": ["authorization_code"],
            "response_types": ["code"],
            "token_endpoint_auth_method": "none",
        },
        201,
    )


FIELDS = ("client_id", "redirect_uri", "code_challenge", "state")
PAGE = """<!doctype html><html lang="en"><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1"><title>Connect MEMORA</title>
<style>body{{font:16px system-ui,sans-serif;max-width:26rem;margin:12vh auto;padding:0 1.25rem;
color:#1c1b1f;background:#fdfcff}}input[name=code]{{font:600 1.4rem ui-monospace,monospace;
letter-spacing:.12em;width:100%;box-sizing:border-box;padding:.7rem;text-transform:uppercase;
border:1px solid #79747e;border-radius:.5rem}}button{{margin-top:1rem;width:100%;padding:.8rem;
font:inherit;border:0;border-radius:2rem;background:#3f51b5;color:#fff}}.bad{{color:#b3261e}}
p{{line-height:1.5}}@media(prefers-color-scheme:dark){{body{{color:#e6e1e5;background:#1c1b1f}}
input[name=code]{{background:#1c1b1f;color:inherit}}}}</style>
<h1>Connect MEMORA</h1>
<p>An assistant at <b>{host}</b> is asking to read your MEMORA transcripts and save its analysis
of them.</p>
<p>To allow it, open the MEMORA app, go to <b>Settings</b>, tap <b>Connect an assistant</b>, and
type the code it shows.</p>
{problem}
<form method="post" action="authorize">{hidden}
<input name="code" aria-label="Code from the MEMORA app" placeholder="XXXXX-XXXXX" maxlength="11"
autocomplete="off" autocapitalize="characters" autofocus required>
<button>Allow</button></form></html>"""


def page(asked: dict[str, str], problem: str = "", status: int = 200) -> HTMLResponse:
    hidden = "".join(
        f'<input type="hidden" name="{name}" value="{html.escape(asked.get(name, ""), quote=True)}">'
        for name in FIELDS
    )
    return HTMLResponse(
        PAGE.format(
            host=html.escape(urlsplit(asked["redirect_uri"]).hostname or ""),
            problem=f'<p class="bad" role="alert">{html.escape(problem)}</p>' if problem else "",
            hidden=hidden,
        ),
        status,
    )


def refusal(asked: dict[str, str]) -> str | None:
    if not allowed(asked.get("redirect_uri", "")):
        return "This request did not come from an assistant MEMORA can connect to."
    if not asked.get("client_id") or not asked.get("code_challenge"):
        return "This request is incomplete. Start again from your assistant."
    return None


@router.get("/authorize")
def authorize(request: Request) -> Response:
    asked = dict(request.query_params)
    problem = refusal(asked)
    if problem or asked.get("code_challenge_method", "S256") != "S256":
        return HTMLResponse(html.escape(problem or "Unsupported sign-in request."), 400)
    return page(asked)


@router.post("/authorize")
async def allow(request: Request) -> Response:
    form = {k: v[0] for k, v in parse_qs((await request.body()).decode()).items()}
    problem = refusal(form)
    if problem:
        return HTMLResponse(html.escape(problem), 400)
    user_id = auth.redeem_assistant_code(form.get("code", ""))
    if user_id is None:
        return page(form, "That code is wrong or has expired. Get a new one in the app.", 401)
    now = time.monotonic()
    for old in [c for c, entry in pending.items() if entry[4] < now]:
        del pending[old]
    code = secrets.token_urlsafe(32)
    pending[code] = (
        user_id,
        form["client_id"],
        form["redirect_uri"],
        form["code_challenge"],
        now + PENDING_SECONDS,
    )
    answer = {"code": code} | ({"state": form["state"]} if form.get("state") else {})
    joiner = "&" if urlsplit(form["redirect_uri"]).query else "?"
    return RedirectResponse(form["redirect_uri"] + joiner + urlencode(answer), 302)


@router.post("/token")
async def token(request: Request) -> JSONResponse:
    form = {k: v[0] for k, v in parse_qs((await request.body()).decode()).items()}
    entry = pending.pop(form.get("code", ""), None)
    proof = base64.urlsafe_b64encode(
        hashlib.sha256(form.get("code_verifier", "").encode()).digest()
    ).rstrip(b"=")
    if (
        form.get("grant_type") != "authorization_code"
        or entry is None
        or entry[4] < time.monotonic()
        or form.get("client_id") != entry[1]
        or form.get("redirect_uri") != entry[2]
        or not secrets.compare_digest(proof, entry[3].encode())
    ):
        return JSONResponse({"error": "invalid_grant"}, 400)
    return JSONResponse(
        {
            "access_token": auth.new_token(entry[0], "mcp"),
            "token_type": "Bearer",
            "expires_in": settings().session_days * 86400,
        },
        headers={"Cache-Control": "no-store"},
    )
