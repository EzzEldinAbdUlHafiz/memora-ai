"""Tells an address the user chose when a transcript or an analysis is ready.

The server fetches an address a user typed, so it must never be made to call machines on its own
network: only https addresses that resolve to public IP addresses are accepted, checked both when
saved and again before every delivery, and redirects are not followed.
"""

import hashlib
import hmac
import ipaddress
import json
import socket
from urllib.parse import urlsplit
from uuid import UUID

import httpx

from . import export
from .db import as_user

EVENTS = ("transcript.ready", "analysis.saved")


class BadAddress(Exception):
    pass


def check_address(url: str) -> None:
    parts = urlsplit(url)
    if parts.scheme != "https" or not parts.hostname or parts.username or len(url) > 500:
        raise BadAddress("webhook_must_be_https")
    try:
        found = socket.getaddrinfo(parts.hostname, parts.port or 443, proto=socket.IPPROTO_TCP)
    except OSError as error:
        raise BadAddress("webhook_host_not_found") from error
    if not found or not all(ipaddress.ip_address(a[4][0]).is_global for a in found):
        raise BadAddress("webhook_must_be_public")


def sign(secret: str, body: bytes) -> str:
    return "sha256=" + hmac.new(secret.encode(), body, hashlib.sha256).hexdigest()


def deliver(user_id: UUID, session_id: UUID, event: str) -> str | None:
    """Sends one event. Returns what happened, or None when there is nothing to send."""
    with as_user(user_id) as conn:
        hook = conn.execute(
            "SELECT h.workspace_id, h.url, h.secret FROM webhooks h"
            " JOIN sessions s ON s.workspace_id = h.workspace_id WHERE s.id = %s",
            [session_id],
        ).fetchone()
        data = hook and export.recording(conn, session_id)
    if not hook or not data:
        return None
    body = json.dumps(
        {"event": event, "recording": data, "markdown": export.markdown(data)}, ensure_ascii=False
    ).encode()
    try:
        check_address(hook["url"])
        reply = httpx.post(
            hook["url"],
            content=body,
            timeout=10,
            follow_redirects=False,
            headers={
                "Content-Type": "application/json",
                "X-Memora-Event": event,
                "X-Memora-Signature": sign(hook["secret"], body),
            },
        )
        status = f"{reply.status_code}"
    except BadAddress as error:
        status = str(error)
    except httpx.HTTPError as error:
        status = type(error).__name__
    with as_user(user_id) as conn:
        conn.execute(
            "UPDATE webhooks SET last_status = %s, last_at = now() WHERE workspace_id = %s",
            [f"{event}: {status}", hook["workspace_id"]],
        )
    return status
