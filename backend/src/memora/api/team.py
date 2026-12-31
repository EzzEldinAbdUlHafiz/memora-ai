"""Sharing a Business workspace with teammates, its webhook, and its digests."""

import secrets
from uuid import UUID

from fastapi import APIRouter, HTTPException
from psycopg.errors import InsufficientPrivilege

from .. import auth, webhooks
from ..auth import CurrentUser
from ..db import as_user
from .schemas import Digest, Invite, JoinCode, Joined, Member, NewWebhook, Webhook

router = APIRouter(prefix="/v1")


@router.post("/workspaces/{workspace_id}/invite")
def invite(workspace_id: UUID, user_id: CurrentUser) -> Invite:
    """A one-time code a teammate types to join. Only the owner of a Business workspace."""
    code = auth.new_code()
    with as_user(user_id) as conn:
        try:
            conn.execute(
                "SELECT invite_to_workspace(%s, %s, %s)",
                [workspace_id, auth.code_hash(code, "invite"), auth.INVITE_HOURS],
            )
        except InsufficientPrivilege as error:
            raise HTTPException(403, "only_the_owner_of_a_business_workspace_can_invite") from error
    return Invite(code=code, hours=auth.INVITE_HOURS)


@router.post("/workspaces/join")
def join(body: JoinCode, user_id: CurrentUser) -> Joined:
    with as_user(user_id) as conn:
        joined = conn.execute(
            "SELECT join_workspace(%s) AS id", [auth.code_hash(body.code, "invite")]
        ).fetchone()["id"]
    if joined is None:
        raise HTTPException(404, "invite_wrong_or_expired")
    return Joined(workspace_id=joined)


@router.get("/workspaces/{workspace_id}/members")
def members(workspace_id: UUID, user_id: CurrentUser) -> list[Member]:
    with as_user(user_id) as conn:
        people = conn.execute("SELECT * FROM workspace_people(%s)", [workspace_id]).fetchall()
    if not people:
        raise HTTPException(404, "workspace_not_found")
    return people


@router.delete("/workspaces/{workspace_id}/members/{member_id}", status_code=204)
def remove_member(workspace_id: UUID, member_id: UUID, user_id: CurrentUser) -> None:
    """The owner removes a teammate, or a teammate leaves. Their recordings stay in the workspace."""
    with as_user(user_id) as conn:
        removed = conn.execute(
            "SELECT remove_member(%s, %s) AS done", [workspace_id, member_id]
        ).fetchone()["done"]
    if not removed:
        raise HTTPException(404, "member_not_found")


def _member(conn, workspace_id: UUID) -> None:
    if not conn.execute("SELECT 1 FROM workspaces WHERE id = %s", [workspace_id]).fetchone():
        raise HTTPException(404, "workspace_not_found")


@router.get("/workspaces/{workspace_id}/webhook")
def get_webhook(workspace_id: UUID, user_id: CurrentUser) -> Webhook:
    with as_user(user_id) as conn:
        hook = conn.execute(
            "SELECT url, last_status, last_at FROM webhooks WHERE workspace_id = %s", [workspace_id]
        ).fetchone()
    if hook is None:
        raise HTTPException(404, "no_webhook")
    return Webhook(**hook)


@router.put("/workspaces/{workspace_id}/webhook")
def set_webhook(workspace_id: UUID, body: NewWebhook, user_id: CurrentUser) -> Webhook:
    """Sets the address told about new transcripts and analyses. The secret is shown this once."""
    try:
        webhooks.check_address(body.url)
    except webhooks.BadAddress as error:
        raise HTTPException(422, str(error)) from error
    secret = secrets.token_urlsafe(24)
    with as_user(user_id) as conn:
        _member(conn, workspace_id)
        conn.execute(
            "INSERT INTO webhooks (workspace_id, url, secret) VALUES (%s, %s, %s)"
            " ON CONFLICT (workspace_id) DO UPDATE SET url = EXCLUDED.url,"
            " secret = EXCLUDED.secret, last_status = NULL, last_at = NULL",
            [workspace_id, body.url, secret],
        )
    return Webhook(url=body.url, secret=secret)


@router.delete("/workspaces/{workspace_id}/webhook", status_code=204)
def delete_webhook(workspace_id: UUID, user_id: CurrentUser) -> None:
    with as_user(user_id) as conn:
        conn.execute("DELETE FROM webhooks WHERE workspace_id = %s", [workspace_id])


@router.get("/digests")
def digests(user_id: CurrentUser, workspace_id: UUID) -> list[Digest]:
    """What the user's assistant wrote about a span of days, newest first."""
    with as_user(user_id) as conn:
        return conn.execute(
            "SELECT id, period_start, period_end, body, created_at FROM digests"
            " WHERE workspace_id = %s ORDER BY period_end DESC, created_at DESC LIMIT 30",
            [workspace_id],
        ).fetchall()
