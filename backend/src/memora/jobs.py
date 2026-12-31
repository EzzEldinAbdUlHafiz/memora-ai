"""Background jobs, kept in the same PostgreSQL database."""

import asyncio
import logging
import sys
from functools import lru_cache
from uuid import UUID

from procrastinate import App, JobContext, PsycopgConnector, RetryStrategy
from psycopg import Connection

from . import pipeline, webhooks
from .config import settings
from .db import as_user
from .speech.engine import QwenCleo, SpeechEngineUnavailable, connect

log = logging.getLogger(__name__)

MAX_RETRIES = 5

app = App(
    connector=PsycopgConnector(
        conninfo=settings().database_url, kwargs={"options": "-c search_path=jobs"}
    )
)


@lru_cache
def engine() -> QwenCleo:
    return connect(settings().speech_url)


@app.task(
    name="transcribe",
    pass_context=True,
    retry=RetryStrategy(
        max_attempts=MAX_RETRIES,
        wait=20,
        linear_wait=60,
        retry_exceptions=[SpeechEngineUnavailable],
    ),
)
def transcribe(context: JobContext, user_id: str, session_id: str) -> None:
    user, session = UUID(user_id), UUID(session_id)
    try:
        pipeline.transcribe_session(user, session, engine())
        with as_user(user) as conn:
            enqueue_webhook(conn, user, session, "transcript.ready")
    except SpeechEngineUnavailable:
        if context.job.attempts < MAX_RETRIES:
            pipeline.set_waiting(user, session, "speech_engine_unavailable")
        else:
            pipeline.set_failed(user, session, "speech_engine_unavailable")
        raise
    except Exception:
        pipeline.set_failed(user, session, "internal_error")
        raise


@app.periodic(cron="*/15 * * * *")
@app.task(name="delete_expired_audio")
def delete_expired_audio(timestamp: int) -> None:
    removed = pipeline.delete_expired_audio()
    if removed:
        log.info("deleted expired audio of %d sessions", removed)


@app.periodic(cron="* * * * *")
@app.task(name="restart_stalled_jobs", pass_context=True)
async def restart_stalled_jobs(context: JobContext, timestamp: int) -> None:
    """Jobs whose worker was killed would otherwise stay "doing" forever."""
    for job in await app.job_manager.get_stalled_jobs():
        await app.job_manager.retry_job(job)


@app.task(name="deliver_webhook", retry=RetryStrategy(max_attempts=3, wait=60))
def deliver_webhook(user_id: str, session_id: str, event: str) -> None:
    status = webhooks.deliver(UUID(user_id), UUID(session_id), event)
    if status is not None and not status.startswith("2"):
        raise RuntimeError(f"webhook answered {status}")


def enqueue_webhook(conn: Connection, user_id: UUID, session_id: UUID, event: str) -> None:
    """Queues a delivery if the recording's workspace has a webhook. Same transaction as the caller."""
    wanted = conn.execute(
        "SELECT 1 FROM webhooks h JOIN sessions s ON s.workspace_id = h.workspace_id"
        " WHERE s.id = %s",
        [session_id],
    ).fetchone()
    if wanted:
        deliver_webhook.configure(connection=conn).defer(
            user_id=str(user_id), session_id=str(session_id), event=event
        )


def enqueue_transcription(conn: Connection, user_id: UUID, session_id: UUID) -> None:
    """Queue inside the caller's transaction, so status and job are saved together."""
    transcribe.configure(connection=conn, lock=str(session_id)).defer(
        user_id=str(user_id), session_id=str(session_id)
    )


def run_worker() -> None:
    # psycopg cannot use the default event loop on Windows.
    loop_factory = asyncio.SelectorEventLoop if sys.platform == "win32" else None

    async def main() -> None:
        async with app.open_async():
            await app.run_worker_async(concurrency=1)

    asyncio.run(main(), loop_factory=loop_factory)
