"""Recordings: creating, listing, reading, renaming, moving, uploading and keeping audio."""

from collections.abc import Iterator
from contextlib import contextmanager
from datetime import datetime
from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, HTTPException, Path, Query, Request, Response
from fastapi.concurrency import run_in_threadpool
from fastapi.responses import FileResponse
from psycopg import Connection
from psycopg.errors import ForeignKeyViolation, InsufficientPrivilege

from .. import export, storage
from ..auth import CurrentUser
from ..db import as_user
from ..jobs import enqueue_transcription
from .schemas import (
    NewSession,
    Session,
    SessionChange,
    SessionWithTranscript,
    UploadComplete,
)
from .tasks import TASK_COLUMNS

router = APIRouter(prefix="/v1")


SESSION_COLUMNS = (
    "id, workspace_id, title, started_at, status, error, duration_ms, transcribed_ms,"
    " audio_deleted_at, summary, folder_id, keep_audio, created_by"
)


def _audio_dir(row: dict):
    """Audio is filed under the person who recorded it, whoever is asking."""
    return storage.session_dir(row["created_by"] or UUID(int=0), row["id"])


@contextmanager
def _session(user_id: UUID, session_id: UUID) -> Iterator[tuple[Connection, dict]]:
    """The session, locked against other changes, or 404 if this user cannot see it."""
    with as_user(user_id) as conn:
        row = conn.execute(
            f"SELECT {SESSION_COLUMNS} FROM sessions WHERE id = %s FOR UPDATE", [session_id]
        ).fetchone()
        if row is None:
            raise HTTPException(404, "session_not_found")
        yield conn, row


@router.put("/sessions/{session_id}")
def create_session(session_id: UUID, body: NewSession, user_id: CurrentUser) -> Session:
    """The phone picks the ID, so it can create a session offline and safely repeat this call."""
    with as_user(user_id) as conn:
        try:
            conn.execute(
                "INSERT INTO sessions"
                " (id, workspace_id, created_by, title, started_at, consent_confirmed_at,"
                " keep_audio) VALUES (%s, %s, %s, %s, %s, now(), %s) ON CONFLICT (id) DO NOTHING",
                [
                    session_id,
                    body.workspace_id,
                    user_id,
                    body.title,
                    body.started_at,
                    body.keep_audio,
                ],
            )
        except InsufficientPrivilege as error:
            raise HTTPException(404, "workspace_not_found") from error
        row = conn.execute(
            f"SELECT {SESSION_COLUMNS} FROM sessions WHERE id = %s", [session_id]
        ).fetchone()
    if row is None:
        raise HTTPException(409, "session_id_taken")
    return Session(**row)


@router.get("/sessions")
def list_sessions(
    user_id: CurrentUser,
    workspace_id: UUID,
    before: Annotated[UUID | None, Query(description="Last session ID of the page before")] = None,
    limit: Annotated[int, Query(ge=1, le=100)] = 50,
    folder_id: UUID | None = None,
    recorded_from: Annotated[datetime | None, Query(description="Recorded at or after")] = None,
    recorded_to: Annotated[datetime | None, Query(description="Recorded before")] = None,
    name: Annotated[str | None, Query(max_length=200, description="Part of the name")] = None,
) -> list[Session]:
    with as_user(user_id) as conn:
        return conn.execute(
            f"""
            SELECT {SESSION_COLUMNS} FROM sessions
            WHERE workspace_id = %(workspace)s AND (%(before)s::uuid IS NULL OR
              (started_at, id) < (SELECT started_at, id FROM sessions WHERE id = %(before)s))
              AND (%(folder)s::uuid IS NULL OR folder_id = %(folder)s)
              AND (%(from)s::timestamptz IS NULL OR started_at >= %(from)s)
              AND (%(to)s::timestamptz IS NULL OR started_at < %(to)s)
              AND (%(name)s::text IS NULL
                   OR ar_norm(title) LIKE '%%' || ar_norm(%(name)s) || '%%')
            ORDER BY started_at DESC, id DESC LIMIT %(limit)s
            """,
            {
                "workspace": workspace_id,
                "before": before,
                "limit": limit,
                "folder": folder_id,
                "from": recorded_from,
                "to": recorded_to,
                "name": name and name.strip() or None,
            },
        ).fetchall()


@router.get("/sessions/{session_id}")
def get_session(session_id: UUID, user_id: CurrentUser) -> SessionWithTranscript:
    with _session(user_id, session_id) as (conn, row):
        segments = conn.execute(
            "SELECT start_ms, end_ms, speaker, body FROM segments"
            " WHERE session_id = %s ORDER BY start_ms",
            [session_id],
        )
        tasks = conn.execute(
            f"SELECT {TASK_COLUMNS} FROM tasks t WHERE session_id = %s ORDER BY position",
            [session_id],
        ).fetchall()
        noted = conn.execute(
            "SELECT id, kind, body, start_ms FROM decisions WHERE session_id = %s"
            " ORDER BY position",
            [session_id],
        ).fetchall()
        return SessionWithTranscript(
            **row,
            segments=segments.fetchall(),
            tasks=tasks,
            decisions=[n for n in noted if n["kind"] == "decision"],
            goals=[n for n in noted if n["kind"] == "goal"],
        )


@router.patch("/sessions/{session_id}")
def change_session(session_id: UUID, body: SessionChange, user_id: CurrentUser) -> Session:
    """Renames a recording, or moves it into or out of a folder."""
    changes = body.model_dump(include=body.model_fields_set & {"title", "folder_id"})
    if changes.get("title", "") is None:
        raise HTTPException(422, "title_cannot_be_empty")
    with _session(user_id, session_id) as (conn, row):
        try:
            for column, value in changes.items():
                conn.execute(  # the column names come from the model above, never the request
                    f"UPDATE sessions SET {column} = %s WHERE id = %s", [value, session_id]
                )
        except ForeignKeyViolation as error:
            raise HTTPException(404, "folder_not_found") from error
        return Session(**row | changes)


@router.get("/sessions/{session_id}/export")
def export_session(session_id: UUID, user_id: CurrentUser) -> Response:
    """The recording as a Markdown document: summary, goals, decisions, tasks and transcript."""
    with as_user(user_id) as conn:
        data = export.recording(conn, session_id)
    if data is None:
        raise HTTPException(404, "session_not_found")
    return Response(export.markdown(data), media_type="text/markdown; charset=utf-8")


@router.delete("/sessions/{session_id}", status_code=204)
def delete_session(session_id: UUID, user_id: CurrentUser) -> None:
    with _session(user_id, session_id) as (conn, row):
        role = conn.execute(
            "SELECT role FROM workspace_members WHERE workspace_id = %s", [row["workspace_id"]]
        ).fetchone()["role"]
        if row["created_by"] != user_id and role != "owner":
            raise HTTPException(403, "only_the_recorder_or_owner_can_delete")
        conn.execute("DELETE FROM sessions WHERE id = %s", [session_id])
    storage.delete_audio(_audio_dir(row))


@router.put("/sessions/{session_id}/audio/{part}", status_code=204)
async def upload_part(
    session_id: UUID,
    part: Annotated[int, Path(ge=1, le=10_000)],
    request: Request,
    user_id: CurrentUser,
) -> None:
    """Raw bytes of one part of the recording, numbered from 1. Repeat a part to replace it."""

    def check() -> dict:
        with _session(user_id, session_id) as (_, row):
            if row["status"] != "uploading":
                raise HTTPException(409, "upload_already_complete")
            return row

    row = await run_in_threadpool(check)
    try:
        with storage.PartWriter(_audio_dir(row), part) as writer:
            async for data in request.stream():
                await run_in_threadpool(writer.write, data)
    except storage.UploadTooLarge as error:
        raise HTTPException(413, "audio_too_large") from error


@router.get("/sessions/{session_id}/audio")
def play_audio(session_id: UUID, user_id: CurrentUser) -> FileResponse:
    """The recording as it was uploaded, if the user chose to keep it. Supports seeking."""
    with _session(user_id, session_id) as (_, row):
        pass
    kept = storage.kept_audio(_audio_dir(row))
    if kept is None:
        raise HTTPException(404, "audio_not_kept")
    return FileResponse(kept, media_type="application/octet-stream")


@router.delete("/sessions/{session_id}/audio", status_code=204)
def delete_kept_audio(session_id: UUID, user_id: CurrentUser) -> None:
    """Deletes kept audio and keeps the transcript."""
    with _session(user_id, session_id) as (conn, row):
        if row["status"] != "ready":
            raise HTTPException(409, "session_not_ready")
        storage.delete_audio(_audio_dir(row))
        conn.execute(
            "UPDATE sessions SET audio_deleted_at = coalesce(audio_deleted_at, now()),"
            " keep_audio = false WHERE id = %s",
            [session_id],
        )


@router.post("/sessions/{session_id}/audio/complete", status_code=202)
def complete_upload(session_id: UUID, body: UploadComplete, user_id: CurrentUser) -> Session:
    """All parts are uploaded. The server joins them in order and queues the transcription."""
    with _session(user_id, session_id) as (conn, row):
        if row["status"] != "uploading":
            return Session(**row)  # a repeated call after a lost reply
        if not storage.has_all_parts(_audio_dir(row), body.parts):
            raise HTTPException(409, "parts_missing")
        return _queue(conn, user_id, row)


@router.post("/sessions/{session_id}/retry", status_code=202)
def retry_transcription(session_id: UUID, user_id: CurrentUser) -> Session:
    """Try a failed session again. If its audio is already gone, upload it again instead."""
    with _session(user_id, session_id) as (conn, row):
        if row["status"] != "failed":
            raise HTTPException(409, "session_not_failed")
        if storage.has_audio(_audio_dir(row)):
            return _queue(conn, user_id, row)
        conn.execute("DELETE FROM segments WHERE session_id = %s", [session_id])
        return _set_status(conn, row, "uploading")


def _queue(conn: Connection, user_id: UUID, row: dict) -> Session:
    enqueue_transcription(conn, row["created_by"] or user_id, row["id"])
    return _set_status(conn, row, "queued")


def _set_status(conn: Connection, row: dict, status: str) -> Session:
    changed = conn.execute(
        "UPDATE sessions SET status = %s, error = NULL, audio_deleted_at = NULL"
        f" WHERE id = %s RETURNING {SESSION_COLUMNS}",
        [status, row["id"]],
    ).fetchone()
    return Session(**changed)
