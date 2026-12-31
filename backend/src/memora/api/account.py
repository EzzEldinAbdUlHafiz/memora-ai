"""Sign-in, the signed-in person, and the code that links an assistant."""

from typing import Literal

from fastapi import APIRouter

from .. import auth, storage
from ..auth import Bearer, CurrentUser
from ..config import settings
from ..db import as_user
from .schemas import (
    AccessToken,
    AssistantCode,
    DevLogin,
    IdToken,
    Me,
)

router = APIRouter(prefix="/v1")


@router.post("/auth/logout", status_code=204)
def sign_out(user_id: CurrentUser, credentials: Bearer) -> None:
    auth.sign_out(user_id, credentials.credentials)


@router.post("/auth/{provider}")
def sign_in(provider: Literal["google", "apple"], body: IdToken) -> AccessToken:
    return AccessToken(access_token=auth.sign_in(*auth.verify_id_token(provider, body.id_token)))


@router.get("/me")
def me(user_id: CurrentUser) -> Me:
    with as_user(user_id) as conn:
        user = conn.execute("SELECT id, email FROM users").fetchone()
        workspaces = conn.execute("SELECT * FROM my_workspaces()")
        return Me(**user, workspaces=workspaces.fetchall())


@router.delete("/me", status_code=204)
def delete_account(user_id: CurrentUser) -> None:
    with as_user(user_id) as conn:
        conn.execute("SELECT delete_my_account()")
    storage.delete_user_audio(user_id)


@router.post("/assistant-code")
def assistant_code(user_id: CurrentUser) -> AssistantCode:
    """A code the user types on the sign-in page their assistant opens. It works once."""
    return AssistantCode(
        code=auth.new_assistant_code(user_id),
        minutes=auth.CODE_MINUTES,
        url=settings().public_url and settings().public_url.rstrip("/") + "/mcp",
    )


def dev_sign_in(body: DevLogin) -> AccessToken:
    return AccessToken(access_token=auth.sign_in(f"dev|{body.email}", body.email))
