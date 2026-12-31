"""Upload to searchable transcript, with a scripted speech engine and everything else real."""

import asyncio
import os
import sys
import time
from uuid import UUID

import pytest

from memora import jobs, pipeline, storage
from memora.speech.engine import SpeechEngineUnavailable

FIRST = "Okay أنا اتولدت في القاهرة وتعليمي كان مدارس language"
SECOND = "الـ major هو computer science وبندرس الـ software"


class ScriptedEngine:
    """Returns or raises the given results in order."""

    def __init__(self, *results):
        self.results = list(results)

    def transcribe(self, samples):
        result = self.results.pop(0)
        if callable(result):
            result = result()
        if isinstance(result, Exception):
            raise result
        return result


@pytest.fixture
def get(client):
    def _get(user, session_id):
        return client.get(f"/v1/sessions/{session_id}", headers=user.headers).json()

    return _get


def transcribe(user, session_id, *results):
    pipeline.transcribe_session(UUID(user.id), UUID(session_id), ScriptedEngine(*results))


def audio_folder(user, session_id):
    return storage.session_dir(UUID(user.id), UUID(session_id))


def test_upload_becomes_a_transcript_and_the_audio_is_deleted(user, upload, conversation, get):
    middle = len(conversation) // 2
    session_id = upload(user, conversation[:middle], conversation[middle:])
    assert get(user, session_id)["status"] == "queued"

    transcribe(user, session_id, FIRST, SECOND)

    session = get(user, session_id)
    assert (session["status"], session["error"]) == ("ready", None)
    assert session["transcribed_ms"] == session["duration_ms"] == pytest.approx(37_300, abs=200)
    assert [s["body"] for s in session["segments"]] == [FIRST, SECOND]
    assert session["segments"][1]["start_ms"] == pytest.approx(17_200, abs=500)
    assert session["audio_deleted_at"]
    assert not audio_folder(user, session_id).exists()


def test_a_crash_resumes_where_it_stopped(user, upload, conversation, get):
    session_id = upload(user, conversation)
    with pytest.raises(SpeechEngineUnavailable):
        transcribe(user, session_id, FIRST, SpeechEngineUnavailable())
    assert audio_folder(user, session_id).exists()

    transcribe(user, session_id, SECOND)

    assert [s["body"] for s in get(user, session_id)["segments"]] == [FIRST, SECOND]


def test_a_crash_before_deleting_the_audio_is_finished_later(
    user, upload, conversation, get, monkeypatch
):
    session_id = upload(user, conversation)
    with monkeypatch.context() as patch:
        patch.setattr(storage, "delete_audio", lambda folder: (_ for _ in ()).throw(OSError()))
        with pytest.raises(OSError):
            transcribe(user, session_id, FIRST, SECOND)
    assert get(user, session_id)["audio_deleted_at"] is None

    transcribe(user, session_id)  # the engine is not called again

    assert get(user, session_id)["audio_deleted_at"]
    assert not audio_folder(user, session_id).exists()


def test_unreadable_upload_fails_and_can_be_uploaded_again(client, user, upload, conversation, get):
    session_id = upload(user, b"this is not audio" * 100)
    transcribe(user, session_id)
    session = get(user, session_id)
    assert (session["status"], session["error"]) == ("failed", "unreadable_audio")
    assert not audio_folder(user, session_id).exists()

    retry = client.post(f"/v1/sessions/{session_id}/retry", headers=user.headers)

    assert retry.json()["status"] == "uploading"


def test_session_deleted_during_transcription_leaves_nothing_behind(
    client, user, upload, conversation
):
    session_id = upload(user, conversation)

    def delete_then_answer():
        assert client.delete(f"/v1/sessions/{session_id}", headers=user.headers).status_code == 204
        return FIRST

    transcribe(user, session_id, delete_then_answer)

    assert client.get(f"/v1/sessions/{session_id}", headers=user.headers).status_code == 404
    assert not audio_folder(user, session_id).exists()


def test_old_audio_is_deleted_even_if_it_was_never_transcribed(user, upload, conversation, get):
    old, recent = upload(user, conversation), upload(user, conversation)
    folder = audio_folder(user, old)
    two_days_ago = time.time() - 48 * 3600
    for path in [*folder.iterdir(), folder]:
        os.utime(path, (two_days_ago, two_days_ago))

    assert pipeline.delete_expired_audio() == 1

    assert not folder.exists()
    assert get(user, old)["error"] == "audio_expired"
    assert audio_folder(user, recent).exists()


def run_queued_jobs():
    async def main():
        async with jobs.app.open_async():
            await jobs.app.run_worker_async(
                wait=False, concurrency=1, install_signal_handlers=False, listen_notify=False
            )

    loop_factory = asyncio.SelectorEventLoop if sys.platform == "win32" else None
    asyncio.run(main(), loop_factory=loop_factory)


def test_worker_picks_up_the_upload_and_waits_when_the_engine_is_down(
    user, upload, conversation, get, monkeypatch
):
    from memora.db import as_nobody

    with as_nobody() as conn:
        conn.execute("DELETE FROM procrastinate_jobs WHERE status = 'todo'")
    down, fine = upload(user, conversation), upload(user, conversation)
    engine = ScriptedEngine(SpeechEngineUnavailable(), FIRST, SECOND)
    monkeypatch.setattr(jobs, "engine", lambda: engine)

    run_queued_jobs()

    waiting = get(user, down)
    assert (waiting["status"], waiting["error"]) == ("queued", "speech_engine_unavailable")
    assert get(user, fine)["status"] == "ready"


@pytest.mark.parametrize(
    "query",
    ["software", "Computer", "القاهره", "القاهرة", "اتولدت", "major", "softwar"],
)
def test_search_finds_arabic_and_english_words(client, user, upload, conversation, query):
    session_id = upload(user, conversation)
    transcribe(user, session_id, FIRST, SECOND)

    def hits(workspace):
        reply = client.get(
            "/v1/search", headers=user.headers, params={"workspace_id": workspace, "q": query}
        )
        return [hit["session_id"] for hit in reply.json()]

    assert hits(user.business) == [session_id]
    assert hits(user.personal) == []


def test_audio_the_user_chose_to_keep_stays_and_can_be_played(
    client, user, sign_in, conversation, get
):
    from uuid import uuid4

    session_id = str(uuid4())
    new = {
        "workspace_id": user.business,
        "started_at": "2026-12-30T10:00:00Z",
        "consent_confirmed": True,
        "keep_audio": True,
    }
    assert (
        client.put(f"/v1/sessions/{session_id}", headers=user.headers, json=new).status_code == 200
    )
    client.put(f"/v1/sessions/{session_id}/audio/1", headers=user.headers, content=conversation)
    client.post(
        f"/v1/sessions/{session_id}/audio/complete", headers=user.headers, json={"parts": 1}
    )
    assert client.get(f"/v1/sessions/{session_id}/audio", headers=user.headers).status_code == 404

    transcribe(user, session_id, FIRST, SECOND)

    session = get(user, session_id)
    assert (session["status"], session["keep_audio"], session["audio_deleted_at"]) == (
        "ready",
        True,
        None,
    )
    played = client.get(f"/v1/sessions/{session_id}/audio", headers=user.headers)
    assert played.content == conversation
    part = client.get(
        f"/v1/sessions/{session_id}/audio", headers=user.headers | {"Range": "bytes=10-19"}
    )
    assert (part.status_code, part.content) == (206, conversation[10:20])
    other = sign_in()
    assert client.get(f"/v1/sessions/{session_id}/audio", headers=other.headers).status_code == 404

    folder = audio_folder(user, session_id)
    long_ago = time.time() - 30 * 24 * 3600
    for path in [*folder.iterdir(), folder]:
        os.utime(path, (long_ago, long_ago))
    assert pipeline.delete_expired_audio() == 0, "kept audio is never cleaned up"

    assert (
        client.delete(f"/v1/sessions/{session_id}/audio", headers=other.headers).status_code == 404
    )
    assert (
        client.delete(f"/v1/sessions/{session_id}/audio", headers=user.headers).status_code == 204
    )
    session = get(user, session_id)
    assert session["audio_deleted_at"] and not session["keep_audio"] and session["segments"]
    assert not folder.exists()
    assert client.get(f"/v1/sessions/{session_id}/audio", headers=user.headers).status_code == 404
