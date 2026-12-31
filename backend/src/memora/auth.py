"""Sign-in with Google or Apple, and the access tokens this API issues itself."""

import hashlib
import secrets
from functools import lru_cache
from typing import Annotated, NamedTuple
from uuid import UUID

import jwt
from fastapi import Depends, HTTPException, Request
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from .config import settings
from .db import as_nobody, as_user


class Provider(NamedTuple):
    keys_url: str
    issuers: list[str]


PROVIDERS = {
    "google": Provider(
        "https://www.googleapis.com/oauth2/v3/certs",
        ["https://accounts.google.com", "accounts.google.com"],
    ),
    "apple": Provider("https://appleid.apple.com/auth/keys", ["https://appleid.apple.com"]),
}


@lru_cache
def _keys(url: str) -> jwt.PyJWKClient:
    return jwt.PyJWKClient(url, timeout=10)


def verify_id_token(provider_name: str, id_token: str) -> tuple[str, str | None]:
    """Check an ID token from the phone. Returns (stable user key, email)."""
    provider = PROVIDERS[provider_name]
    client_ids = getattr(settings(), f"{provider_name}_client_ids")
    if not client_ids:
        raise HTTPException(503, f"{provider_name}_sign_in_not_configured")
    try:
        claims = jwt.decode(
            id_token,
            _keys(provider.keys_url).get_signing_key_from_jwt(id_token),
            algorithms=["RS256"],
            audience=client_ids,
            issuer=provider.issuers,
            options={"require": ["exp", "iat", "sub"]},
        )
    except jwt.PyJWKClientConnectionError as error:
        raise HTTPException(503, "sign_in_provider_unreachable") from error
    except jwt.PyJWTError as error:
        raise HTTPException(401, "invalid_id_token") from error
    return f"{provider_name}|{claims['sub']}", claims.get("email")


def sign_in(provider_sub: str, email: str | None, kind: str = "app") -> str:
    """Create the user on first sign-in and return a new access token.

    kind "mcp" gives a token for an assistant instead: it can read through the MCP server only.
    """
    with as_nobody() as conn:
        user_id = conn.execute(
            "SELECT register_user(%s, %s) AS id", [provider_sub, email]
        ).fetchone()["id"]
    return new_token(user_id, kind)


def new_token(user_id: UUID, kind: str) -> str:
    token = secrets.token_urlsafe(32)
    _store(user_id, kind, token, settings().session_days * 24 * 60)
    return token


def _store(user_id: UUID, kind: str, secret: str, minutes: int) -> None:
    with as_user(user_id) as conn:
        conn.execute(
            "INSERT INTO api_tokens (user_id, kind, token_hash, expires_at)"
            " VALUES (%s, %s, %s, now() + make_interval(mins => %s))",
            [user_id, kind, _hash(secret), minutes],
        )


CODE_MINUTES = 10
CODE_LETTERS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"  # none that look alike


def new_assistant_code(user_id: UUID) -> str:
    """A short code the signed-in user types to link an assistant. It works once."""
    code = "".join(secrets.choice(CODE_LETTERS) for _ in range(10))
    _store(user_id, "mcp", "code:" + code, CODE_MINUTES)  # the prefix stops its use as a token
    return f"{code[:5]}-{code[5:]}"


INVITE_HOURS = 48


def new_code() -> str:
    code = "".join(secrets.choice(CODE_LETTERS) for _ in range(10))
    return f"{code[:5]}-{code[5:]}"


def code_hash(typed: str, purpose: str) -> bytes:
    """The hash a typed code is stored under. The purpose stops one kind being used as another."""
    return _hash(f"{purpose}:" + "".join(c for c in typed.upper() if c.isalnum()))


def redeem_assistant_code(typed: str) -> UUID | None:
    """The user the code belongs to, or None. A code cannot be used twice."""
    secret = "code:" + "".join(c for c in typed.upper() if c.isalnum())
    with as_nobody() as conn:
        user_id = conn.execute(
            "SELECT user_for_token(%s, 'mcp') AS id", [_hash(secret)]
        ).fetchone()["id"]
    if user_id:
        sign_out(user_id, secret)
    return user_id


def sign_out(user_id: UUID, token: str) -> None:
    with as_user(user_id) as conn:
        conn.execute(
            "UPDATE api_tokens SET revoked_at = now() WHERE token_hash = %s", [_hash(token)]
        )


def _hash(token: str) -> bytes:
    return hashlib.sha256(token.encode()).digest()


Bearer = Annotated[HTTPAuthorizationCredentials | None, Depends(HTTPBearer(auto_error=False))]


def _user(credentials: Bearer, kind: str, challenge: str = "Bearer") -> UUID:
    if credentials:
        with as_nobody() as conn:
            row = conn.execute(
                "SELECT user_for_token(%s, %s) AS id", [_hash(credentials.credentials), kind]
            ).fetchone()
        if row["id"]:
            return row["id"]
    raise HTTPException(401, "not_signed_in", headers={"WWW-Authenticate": challenge})


def public_base(request: Request) -> str:
    """This server's address as the outside world sees it."""
    return (settings().public_url or str(request.base_url)).rstrip("/")


def current_user(credentials: Bearer) -> UUID:
    return _user(credentials, "app")


def mcp_user(request: Request, credentials: Bearer) -> UUID:
    """An assistant's token is a separate kind: it opens the MCP server and nothing else."""
    where = f"{public_base(request)}/.well-known/oauth-protected-resource"
    return _user(credentials, "mcp", f'Bearer resource_metadata="{where}"')


CurrentUser = Annotated[UUID, Depends(current_user)]
McpUser = Annotated[UUID, Depends(mcp_user)]
