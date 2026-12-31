"""Database access. Memories are only reachable inside `as_user`."""

from collections.abc import Iterator
from contextlib import contextmanager
from functools import lru_cache
from uuid import UUID

from psycopg import Connection
from psycopg.rows import dict_row
from psycopg_pool import ConnectionPool

from .config import settings


@lru_cache
def pool() -> ConnectionPool:
    return ConnectionPool(
        settings().database_url,
        min_size=1,
        max_size=8,
        kwargs={"row_factory": dict_row, "options": "-c search_path=app,jobs,public"},
        open=True,
    )


@contextmanager
def as_nobody() -> Iterator[Connection]:
    """A transaction with no identity: sign-in and token lookup only."""
    with pool().connection() as conn:
        yield conn


@contextmanager
def as_user(user_id: UUID | str) -> Iterator[Connection]:
    """A transaction that can only see this user's workspaces.

    The identity is local to the transaction, so a pooled connection never keeps it.
    """
    with pool().connection() as conn:
        conn.execute("SELECT set_config('app.user_id', %s, true)", [str(user_id)])
        yield conn
