"""Search over what was said."""

from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Query

from ..auth import CurrentUser
from ..db import as_user
from .schemas import (
    SearchHit,
)

router = APIRouter(prefix="/v1")


@router.get("/search")
def search(
    user_id: CurrentUser,
    workspace_id: UUID,
    q: Annotated[str, Query(min_length=1, max_length=200)],
    limit: Annotated[int, Query(ge=1, le=50)] = 20,
) -> list[SearchHit]:
    """Passages of transcripts in one workspace, best match first."""
    with as_user(user_id) as conn:
        return conn.execute(
            """
            SELECT c.session_id, s.title, s.started_at, c.start_ms, c.end_ms, c.body
            FROM chunks c JOIN sessions s ON s.id = c.session_id
            WHERE c.workspace_id = %(workspace)s
              AND (c.tsv @@ mix_query(%(q)s) OR ar_norm(%(q)s) <%% ar_norm(c.body))
            ORDER BY ts_rank(c.tsv, mix_query(%(q)s))
                   + word_similarity(ar_norm(%(q)s), ar_norm(c.body)) DESC, s.started_at DESC
            LIMIT %(limit)s
            """,
            {"workspace": workspace_id, "q": q, "limit": limit},
        ).fetchall()
