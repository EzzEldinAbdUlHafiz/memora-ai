"""Turns an uploaded recording into a searchable transcript, then deletes the audio unless the
user chose to keep it."""

import logging
from typing import Protocol
from uuid import UUID

import numpy as np
from psycopg import Connection

from . import storage
from .config import settings
from .db import as_user
from .speech.audio import SAMPLE_RATE, AudioRejected, decode
from .speech.pieces import Piece, cut_pieces

log = logging.getLogger(__name__)

PASSAGE_CHARS = 1200  # about 300 tokens of mixed Arabic and English


class SpeechEngine(Protocol):
    """What the pipeline needs from a speech model, so that models can be swapped."""

    def transcribe(self, samples: np.ndarray) -> str:
        """Text spoken in one piece of 16 kHz mono int16 audio."""


class SessionGone(Exception):
    """The user deleted the session or their account while it was being processed."""


def transcribe_session(user_id: UUID, session_id: UUID, engine: SpeechEngine) -> None:
    folder = storage.session_dir(user_id, session_id)
    try:
        with as_user(user_id) as conn:
            row = _update(conn, session_id, "status = status")
        if row["status"] != "ready":  # "ready" here means a crash came between saving and deleting
            _transcribe(user_id, session_id, engine)
        if row["keep_audio"]:
            storage.keep_audio(folder)
            return
        storage.delete_audio(folder)
        with as_user(user_id) as conn:
            _update(conn, session_id, "audio_deleted_at = now()")
    except SessionGone:
        storage.delete_audio(folder)
    except AudioRejected as rejected:
        _set_failed_without_audio(user_id, session_id, rejected.code)


def _transcribe(user_id: UUID, session_id: UUID, engine: SpeechEngine) -> None:
    folder = storage.session_dir(user_id, session_id)
    if not storage.has_audio(folder):
        raise AudioRejected("audio_expired")
    samples = decode(storage.join_parts(folder), settings().max_audio_hours * 3600)
    duration_ms = len(samples) * 1000 // SAMPLE_RATE
    finished = _start(user_id, session_id, duration_ms)

    pieces = cut_pieces(samples)
    log.info("session %s: %d ms of audio, %d pieces", session_id, duration_ms, len(pieces))
    for piece in pieces:
        # Cutting is repeatable, so after a crash the saved pieces can be skipped.
        if piece.start_ms not in finished:
            text = engine.transcribe(samples[piece.start : piece.end])
            _save_piece(user_id, session_id, piece, text)

    with as_user(user_id) as conn:
        row = _update(conn, session_id, "status = 'ready', transcribed_ms = %s", duration_ms)
        _save_passages(conn, session_id, row["workspace_id"])


def _start(user_id: UUID, session_id: UUID, duration_ms: int) -> set[int]:
    """Mark the session as being transcribed; returns the start of each piece already saved."""
    with as_user(user_id) as conn:
        _update(
            conn, session_id, "status = 'transcribing', error = NULL, duration_ms = %s", duration_ms
        )
        saved = conn.execute("SELECT start_ms FROM segments WHERE session_id = %s", [session_id])
        return {row["start_ms"] for row in saved}


def _save_piece(user_id: UUID, session_id: UUID, piece: Piece, text: str) -> None:
    with as_user(user_id) as conn:
        row = _update(conn, session_id, "transcribed_ms = %s", piece.end_ms)
        if text:
            conn.execute(
                "INSERT INTO segments (session_id, workspace_id, start_ms, end_ms, body)"
                " VALUES (%s, %s, %s, %s, %s)",
                [session_id, row["workspace_id"], piece.start_ms, piece.end_ms, text],
            )


def _save_passages(conn: Connection, session_id: UUID, workspace_id: UUID) -> None:
    conn.execute("DELETE FROM chunks WHERE session_id = %s", [session_id])
    conn.execute(
        """
        INSERT INTO chunks (session_id, workspace_id, start_ms, end_ms, body)
        SELECT %(session)s, %(workspace)s, min(start_ms), max(end_ms),
               string_agg(body, E'\n' ORDER BY start_ms)
        FROM (
          SELECT *, (sum(length(body)) OVER (ORDER BY start_ms) - length(body)) / %(size)s AS passage
          FROM segments WHERE session_id = %(session)s) numbered
        GROUP BY passage
        """,
        {"session": session_id, "workspace": workspace_id, "size": PASSAGE_CHARS},
    )


def set_waiting(user_id: UUID, session_id: UUID, code: str) -> None:
    with as_user(user_id) as conn:
        conn.execute(
            "UPDATE sessions SET status = 'queued', error = %s WHERE id = %s", [code, session_id]
        )


def set_failed(user_id: UUID, session_id: UUID, code: str) -> None:
    with as_user(user_id) as conn:
        conn.execute(
            "UPDATE sessions SET status = 'failed', error = %s WHERE id = %s", [code, session_id]
        )


def _set_failed_without_audio(user_id: UUID, session_id: UUID, code: str) -> None:
    storage.delete_audio(storage.session_dir(user_id, session_id))
    with as_user(user_id) as conn:
        conn.execute(
            "UPDATE sessions SET status = 'failed', error = %s, audio_deleted_at = now()"
            " WHERE id = %s",
            [code, session_id],
        )


def delete_expired_audio() -> int:
    """Removes audio past the age limit, whatever state its session is in."""
    removed = 0
    for user_id, session_id in storage.expired_sessions():
        with as_user(user_id) as conn:
            row = conn.execute("SELECT status FROM sessions WHERE id = %s", [session_id]).fetchone()
        if row and row["status"] == "transcribing":
            continue
        if row and row["status"] == "ready":
            storage.delete_audio(storage.session_dir(user_id, session_id))
            with as_user(user_id) as conn:
                _update(conn, session_id, "audio_deleted_at = now()")
        else:
            _set_failed_without_audio(user_id, session_id, "audio_expired")
        removed += 1
    return removed


def _update(conn: Connection, session_id: UUID, change: str, *values: object) -> dict:
    """`change` is always a literal from this file; values are passed separately."""
    row = conn.execute(
        f"UPDATE sessions SET {change} WHERE id = %s RETURNING status, workspace_id, keep_audio",
        [*values, session_id],
    ).fetchone()
    if row is None:
        raise SessionGone
    return row
