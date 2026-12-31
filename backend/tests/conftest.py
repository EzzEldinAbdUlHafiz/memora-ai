"""Tests use a real PostgreSQL: a `memora_test` database beside the development one."""

import os
from pathlib import Path
from types import SimpleNamespace
from uuid import uuid4

import psycopg
import pytest
from dotenv import dotenv_values

ENV = dotenv_values(Path(__file__).parents[1] / ".env")


def _test_url(name: str) -> str:
    return ENV[name].rsplit("/", 1)[0] + "/memora_test"


os.environ["MEMORA_ADMIN_DATABASE_URL"] = _test_url("MEMORA_ADMIN_DATABASE_URL")
os.environ["MEMORA_DATABASE_URL"] = _test_url("MEMORA_DATABASE_URL")
os.environ["MEMORA_DEV_LOGIN"] = "true"
os.environ["MEMORA_GOOGLE_CLIENT_IDS"] = '["test-client"]'


@pytest.fixture(scope="session", autouse=True)
def database():
    from memora.db import pool
    from memora.migrate import migrate

    with psycopg.connect(ENV["MEMORA_ADMIN_DATABASE_URL"], autocommit=True) as admin:
        admin.execute("DROP DATABASE IF EXISTS memora_test WITH (FORCE)")
        admin.execute("CREATE DATABASE memora_test")
    migrate()
    yield
    pool().close()


@pytest.fixture(autouse=True)
def audio_dir(tmp_path, monkeypatch) -> Path:
    from memora.config import settings

    monkeypatch.setattr(settings(), "audio_dir", tmp_path)
    return tmp_path


@pytest.fixture(scope="session")
def client(database):
    from fastapi.testclient import TestClient

    from memora.api import create_app

    return TestClient(create_app())


@pytest.fixture(autouse=True)
def fresh_attempts():
    from memora.passwords import attempts

    attempts.clear()


@pytest.fixture
def sign_in(client):
    """Signs in a new user and returns their id, request headers and workspace ids."""

    def _sign_in() -> SimpleNamespace:
        reply = client.post("/v1/auth/dev", json={"email": f"{uuid4()}@example.com"})
        headers = {"Authorization": f"Bearer {reply.json()['access_token']}"}
        me = client.get("/v1/me", headers=headers).json()
        workspaces = {w["kind"]: w["id"] for w in me["workspaces"]}
        return SimpleNamespace(id=me["id"], headers=headers, **workspaces)

    return _sign_in


@pytest.fixture
def user(sign_in):
    return sign_in()


@pytest.fixture
def new_session(client):
    def _new_session(user, workspace: str | None = None) -> str:
        session_id = str(uuid4())
        reply = client.put(
            f"/v1/sessions/{session_id}",
            headers=user.headers,
            json={
                "workspace_id": workspace or user.business,
                "started_at": "2026-12-30T10:00:00Z",
                "consent_confirmed": True,
            },
        )
        assert reply.status_code == 200, reply.text
        return session_id

    return _new_session


@pytest.fixture
def upload(client, new_session):
    """Creates a session, uploads audio in the given parts and completes the upload."""

    def _upload(user, *parts: bytes, workspace: str | None = None) -> str:
        session_id = new_session(user, workspace)
        for number, data in enumerate(parts, 1):
            reply = client.put(
                f"/v1/sessions/{session_id}/audio/{number}", headers=user.headers, content=data
            )
            assert reply.status_code == 204, reply.text
        reply = client.post(
            f"/v1/sessions/{session_id}/audio/complete",
            headers=user.headers,
            json={"parts": len(parts)},
        )
        assert reply.status_code == 202, reply.text
        return session_id

    return _upload


@pytest.fixture(scope="session")
def conversation() -> bytes:
    return (Path(__file__).parent / "data/conversation.aac").read_bytes()
