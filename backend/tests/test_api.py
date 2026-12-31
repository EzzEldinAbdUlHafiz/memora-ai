"""Sign-in, isolation between users, and the upload rules."""

import datetime
from uuid import UUID, uuid4

import jwt
import pytest
from cryptography.hazmat.primitives.asymmetric import rsa

from memora import pipeline, storage
from memora.config import settings


def test_requests_without_a_valid_token_are_refused(client):
    assert client.get("/v1/me").status_code == 401
    assert client.get("/v1/me", headers={"Authorization": "Bearer wrong"}).status_code == 401


def test_signing_out_ends_the_token(client, user):
    assert client.post("/v1/auth/logout", headers=user.headers).status_code == 204
    assert client.get("/v1/me", headers=user.headers).status_code == 401


@pytest.fixture
def google_token(monkeypatch):
    key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    monkeypatch.setattr(
        jwt.PyJWKClient, "get_signing_key_from_jwt", lambda self, token: key.public_key()
    )

    def _token(**changes):
        now = datetime.datetime.now(datetime.UTC)
        claims = {
            "iss": "https://accounts.google.com",
            "aud": "test-client",
            "sub": str(uuid4()),
            "email": "someone@example.com",
            "iat": now,
            "exp": now + datetime.timedelta(minutes=5),
        }
        return jwt.encode(claims | changes, key, algorithm="RS256")

    return _token


def test_google_sign_in_returns_the_same_user_every_time(client, google_token):
    def user_id():
        reply = client.post("/v1/auth/google", json={"id_token": google_token(sub="fixed")})
        headers = {"Authorization": f"Bearer {reply.json()['access_token']}"}
        return client.get("/v1/me", headers=headers).json()["id"]

    assert user_id() == user_id()


@pytest.mark.parametrize(
    "changes",
    [
        {"aud": "another-app"},
        {"iss": "https://evil.example"},
        {"exp": datetime.datetime(2020, 1, 1, tzinfo=datetime.UTC)},
    ],
)
def test_google_tokens_for_others_or_expired_are_refused(client, google_token, changes):
    reply = client.post("/v1/auth/google", json={"id_token": google_token(**changes)})
    assert reply.status_code == 401


def test_apple_sign_in_is_off_until_configured(client):
    assert client.post("/v1/auth/apple", json={"id_token": "x"}).status_code == 503


def test_another_user_cannot_see_or_touch_a_session(client, user, sign_in, new_session):
    session_id, other = new_session(user), sign_in()
    url = f"/v1/sessions/{session_id}"
    attempts = [
        client.get(url, headers=other.headers),
        client.patch(url, headers=other.headers, json={"title": "mine now"}),
        client.delete(url, headers=other.headers),
        client.put(f"{url}/audio/1", headers=other.headers, content=b"x"),
        client.post(f"{url}/audio/complete", headers=other.headers, json={"parts": 1}),
        client.post(f"{url}/retry", headers=other.headers),
    ]
    assert [reply.status_code for reply in attempts] == [404] * 6
    listing = client.get(
        "/v1/sessions", headers=other.headers, params={"workspace_id": user.business}
    )
    assert listing.json() == []
    assert client.get(url, headers=user.headers).json()["title"] is None


def _new_session_body(workspace_id, **changes):
    return {
        "workspace_id": workspace_id,
        "started_at": "2026-12-30T10:00:00Z",
        "consent_confirmed": True,
    } | changes


def test_a_session_cannot_be_created_in_someone_elses_workspace(client, user, sign_in):
    reply = client.put(
        f"/v1/sessions/{uuid4()}",
        headers=sign_in().headers,
        json=_new_session_body(user.business),
    )
    assert reply.status_code == 404


def test_someone_elses_session_id_cannot_be_reused(client, user, sign_in, new_session):
    other = sign_in()
    reply = client.put(
        f"/v1/sessions/{new_session(user)}",
        headers=other.headers,
        json=_new_session_body(other.business),
    )
    assert reply.status_code == 409


def test_recording_needs_confirmed_consent(client, user):
    reply = client.put(
        f"/v1/sessions/{uuid4()}",
        headers=user.headers,
        json=_new_session_body(user.business, consent_confirmed=False),
    )
    assert reply.status_code == 422


def test_sessions_are_listed_newest_first_in_pages(client, user):
    ids = []
    for day in (1, 2, 3):
        ids.append(str(uuid4()))
        body = _new_session_body(user.personal, started_at=f"2026-12-0{day}T10:00:00Z")
        client.put(f"/v1/sessions/{ids[-1]}", headers=user.headers, json=body)

    def page(**params):
        params = {"workspace_id": user.personal, "limit": 2} | params
        reply = client.get("/v1/sessions", headers=user.headers, params=params)
        return [session["id"] for session in reply.json()]

    assert page() == [ids[2], ids[1]]
    assert page(before=ids[1]) == [ids[0]]


def test_upload_with_a_missing_part_is_not_accepted(client, user, new_session):
    url = f"/v1/sessions/{new_session(user)}/audio"
    client.put(f"{url}/1", headers=user.headers, content=b"one")
    client.put(f"{url}/3", headers=user.headers, content=b"three")
    reply = client.post(f"{url}/complete", headers=user.headers, json={"parts": 3})
    assert (reply.status_code, reply.json()["detail"]) == (409, "parts_missing")


def test_repeated_part_replaces_the_first_and_joining_keeps_the_order(client, user, new_session):
    session_id = new_session(user)
    for number, data in [(2, b"BB"), (1, b"wrong"), (1, b"AA")]:
        client.put(f"/v1/sessions/{session_id}/audio/{number}", headers=user.headers, content=data)
    folder = storage.session_dir(UUID(user.id), UUID(session_id))
    assert storage.join_parts(folder).read_bytes() == b"AABB"


def test_upload_over_the_size_limit_is_refused_and_leaves_no_file(
    client, user, new_session, monkeypatch
):
    monkeypatch.setattr(settings(), "max_audio_mb", 1)
    session_id = new_session(user)
    url = f"/v1/sessions/{session_id}/audio"
    assert client.put(f"{url}/1", headers=user.headers, content=b"x" * 700_000).status_code == 204
    assert client.put(f"{url}/2", headers=user.headers, content=b"x" * 700_000).status_code == 413
    folder = storage.session_dir(UUID(user.id), UUID(session_id))
    assert [path.name for path in folder.iterdir()] == ["part-00001.bin"]


def test_repeating_complete_does_not_queue_twice(client, user, upload):
    session_id = upload(user, b"audio")
    reply = client.post(
        f"/v1/sessions/{session_id}/audio/complete", headers=user.headers, json={"parts": 1}
    )
    assert (reply.status_code, reply.json()["status"]) == (202, "queued")
    from memora.db import as_nobody

    with as_nobody() as conn:
        jobs = conn.execute(
            "SELECT count(*) AS n FROM procrastinate_jobs WHERE args->>'session_id' = %s",
            [session_id],
        ).fetchone()
    assert jobs["n"] == 1


def test_deleting_the_account_removes_everything(client, user, sign_in, upload, conversation):
    session_id = upload(user, conversation)

    class Engine:
        def transcribe(self, samples):
            return "كلام"

    pipeline.transcribe_session(UUID(user.id), UUID(session_id), Engine())
    waiting = upload(user, conversation)
    bystander = sign_in()
    kept = upload(bystander, conversation)

    assert client.delete("/v1/me", headers=user.headers).status_code == 204

    assert client.get("/v1/me", headers=user.headers).status_code == 401
    assert not storage.session_dir(UUID(user.id), UUID(waiting)).parent.exists()
    assert client.get(f"/v1/sessions/{kept}", headers=bystander.headers).status_code == 200
    import psycopg

    # A superuser ignores row-level security, so this sees anything left behind.
    with psycopg.connect(settings().admin_database_url) as admin:
        for table in ("sessions", "segments", "chunks", "workspace_members"):
            left = admin.execute(
                f"SELECT count(*) FROM app.{table} WHERE workspace_id = ANY(%s)",
                [[UUID(user.personal), UUID(user.business)]],
            ).fetchone()[0]
            assert (table, left) == (table, 0)


def test_a_connection_keeps_no_identity_after_use(user, new_session):
    from memora.db import as_nobody, as_user

    new_session(user)
    with as_user(user.id) as conn:
        assert conn.execute("SELECT count(*) AS n FROM sessions").fetchone()["n"] == 1
    with as_nobody() as conn:
        assert conn.execute("SELECT count(*) AS n FROM sessions").fetchone()["n"] == 0


def test_database_never_holds_a_usable_token(user):
    from memora.db import as_user

    token = user.headers["Authorization"].removeprefix("Bearer ")
    with as_user(user.id) as conn:
        row = conn.execute("SELECT t::text AS everything, token_hash FROM api_tokens t").fetchone()
    assert token not in row["everything"]
    assert token.encode() not in row["token_hash"]
