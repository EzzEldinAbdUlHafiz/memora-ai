"""Sign-in with an email and a password.

An account made here is separate from one made with the test sign-in for the same email, so nobody
can claim someone's existing recordings by registering their address.
"""

import hashlib
import secrets
import time
from functools import lru_cache
from threading import Lock
from uuid import UUID

from fastapi import HTTPException

from .db import as_nobody

WINDOW_SECONDS = 15 * 60
TRIES_PER_EMAIL = 10
TRIES_PER_CLIENT = 60


class Attempts:
    """Counts recent tries in memory. The API runs as one process, so this is enough."""

    def __init__(self) -> None:
        self._times: dict[str, list[float]] = {}
        self._lock = Lock()

    def check(self, key: str, limit: int) -> None:
        """Counts one try, or refuses it."""
        now = time.monotonic()
        with self._lock:
            if len(self._times) > 10_000:
                self._times = {k: t for k, t in self._times.items() if t[-1] > now - WINDOW_SECONDS}
            recent = [t for t in self._times.get(key, []) if t > now - WINDOW_SECONDS]
            if len(recent) >= limit:
                raise HTTPException(429, "too_many_attempts")
            self._times[key] = [*recent, now]

    def clear(self, key: str | None = None) -> None:
        with self._lock:
            if key is None:
                self._times.clear()
            else:
                self._times.pop(key, None)


attempts = Attempts()


def _scrypt(password: str, salt: bytes) -> bytes:
    return hashlib.scrypt(password.encode(), salt=salt, n=2**15, r=8, p=1, maxmem=2**26)


def hash_password(password: str) -> str:
    salt = secrets.token_bytes(16)
    return f"{salt.hex()}:{_scrypt(password, salt).hex()}"


def matches(password: str, stored: str) -> bool:
    salt, key = (bytes.fromhex(part) for part in stored.split(":"))
    return secrets.compare_digest(_scrypt(password, salt), key)


@lru_cache
def _nobody() -> str:
    return hash_password(secrets.token_hex(16))


def account(email: str) -> dict | None:
    with as_nobody() as conn:
        return conn.execute("SELECT id, hash FROM password_account(%s)", [email]).fetchone()


def register(email: str, password: str, client: str) -> UUID:
    attempts.check(f"client {client}", TRIES_PER_CLIENT)
    with as_nobody() as conn:
        user_id = conn.execute(
            "SELECT register_with_password(%s, %s) AS id", [email, hash_password(password)]
        ).fetchone()["id"]
    if user_id is None:
        raise HTTPException(409, "email_taken")
    return user_id


def check(email: str, password: str, client: str) -> UUID:
    attempts.check(f"client {client}", TRIES_PER_CLIENT)
    attempts.check(f"email {email}", TRIES_PER_EMAIL)
    found = account(email)
    # An unknown email takes as long as a wrong password, so timing does not reveal who has one.
    right = matches(password, found["hash"] if found else _nobody())
    if not (found and right):
        raise HTTPException(401, "wrong_email_or_password")
    attempts.clear(f"email {email}")
    return found["id"]
