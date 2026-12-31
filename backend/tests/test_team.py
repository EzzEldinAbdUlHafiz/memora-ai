"""Sharing a Business workspace, export, the webhook and digests."""

import json
from uuid import UUID

import httpx
import pytest

from memora import auth, storage, webhooks
from memora.db import as_nobody, as_user

LINE = "أحمد هيبعت الـ report يوم الخميس"


@pytest.fixture
def recording(client, user, new_session):
    """A transcribed recording in the user's Business workspace, with kept audio on disk."""
    session_id = new_session(user)
    with as_user(user.id) as conn:
        conn.execute(
            "UPDATE sessions SET status = 'ready', title = 'Weekly sync', keep_audio = true,"
            " duration_ms = 70000 WHERE id = %s",
            [session_id],
        )
        for table in ("segments", "chunks"):
            conn.execute(
                f"INSERT INTO {table} (session_id, workspace_id, start_ms, end_ms, body)"
                " VALUES (%s, %s, 65000, 70000, %s)",
                [session_id, user.business, LINE],
            )
    folder = storage.session_dir(UUID(user.id), UUID(session_id))
    folder.mkdir(parents=True)
    (folder / "kept").write_bytes(b"SOUND")
    return session_id


def assistant(client, person):
    """Calls this person's MCP tools."""
    email = client.get("/v1/me", headers=person.headers).json()["email"]
    headers = {"Authorization": f"Bearer {auth.sign_in(f'dev|{email}', email, kind='mcp')}"}

    def tool(tool_name, /, **arguments):
        body = {"jsonrpc": "2.0", "id": 1, "method": "tools/call"}
        body["params"] = {"name": tool_name, "arguments": arguments}
        result = client.post("/mcp", headers=headers, json=body).json()["result"]
        return result["content"][0]["text"], result["isError"]

    return tool


def test_a_teammate_joins_with_a_code_and_sees_the_same_recordings(
    client, user, sign_in, recording
):
    mate, stranger = sign_in(), sign_in()
    url = f"/v1/sessions/{recording}"
    assert client.get(url, headers=mate.headers).status_code == 404

    personal = client.post(f"/v1/workspaces/{user.personal}/invite", headers=user.headers)
    assert personal.status_code == 403, "a Personal workspace is never shared"
    not_owner = client.post(f"/v1/workspaces/{user.business}/invite", headers=mate.headers)
    assert not_owner.status_code == 403
    code = client.post(f"/v1/workspaces/{user.business}/invite", headers=user.headers).json()[
        "code"
    ]

    wrong = client.post("/v1/workspaces/join", headers=mate.headers, json={"code": "AAAAA-AAAAA"})
    assert wrong.status_code == 404
    joined = client.post("/v1/workspaces/join", headers=mate.headers, json={"code": code.lower()})
    assert joined.json()["workspace_id"] == user.business
    again = client.post("/v1/workspaces/join", headers=stranger.headers, json={"code": code})
    assert again.status_code == 404, "a code works once"

    spaces = client.get("/v1/me", headers=mate.headers).json()["workspaces"]
    assert [(w["kind"], w["role"]) for w in spaces] == [
        ("personal", "owner"),
        ("business", "owner"),
        ("business", "member"),
    ]
    assert spaces[2]["id"] == user.business and spaces[2]["members"] == 2
    assert spaces[2]["owner_email"] == client.get("/v1/me", headers=user.headers).json()["email"]

    assert client.get(url, headers=mate.headers).json()["segments"][0]["body"] == LINE
    assert client.get(f"{url}/audio", headers=mate.headers).content == b"SOUND"
    assert recording in assistant(client, mate)("list_recordings")[0]
    assert client.get(url, headers=stranger.headers).status_code == 404
    assert client.delete(url, headers=mate.headers).status_code == 403

    people = client.get(f"/v1/workspaces/{user.business}/members", headers=mate.headers).json()
    assert [p["role"] for p in people] == ["owner", "member"]
    members = f"/v1/workspaces/{user.business}/members"
    assert client.get(members, headers=stranger.headers).status_code == 404
    assert client.delete(f"{members}/{mate.id}", headers=stranger.headers).status_code == 404
    assert client.delete(f"{members}/{user.id}", headers=mate.headers).status_code == 404
    assert client.delete(f"{members}/{user.id}", headers=user.headers).status_code == 404

    assert client.delete(f"{members}/{mate.id}", headers=user.headers).status_code == 204
    assert client.get(url, headers=mate.headers).status_code == 404
    assert client.get(f"{url}/audio", headers=mate.headers).status_code == 404
    assert client.delete(url, headers=user.headers).status_code == 204
    assert not storage.session_dir(UUID(user.id), UUID(recording)).exists()


def test_a_teammate_can_record_into_the_shared_workspace(client, user, sign_in, upload):
    mate = sign_in()
    code = client.post(f"/v1/workspaces/{user.business}/invite", headers=user.headers).json()[
        "code"
    ]
    client.post("/v1/workspaces/join", headers=mate.headers, json={"code": code})
    session_id = upload(mate, b"audio", workspace=user.business)
    assert storage.has_audio(storage.session_dir(UUID(mate.id), UUID(session_id)))
    seen = client.get(f"/v1/sessions/{session_id}", headers=user.headers)
    assert seen.json()["status"] == "queued"
    assert client.delete(f"/v1/sessions/{session_id}", headers=user.headers).status_code == 204
    assert not storage.session_dir(UUID(mate.id), UUID(session_id)).exists()


def test_export_is_a_readable_document(client, user, sign_in, recording):
    tool = assistant(client, user)
    tool(
        "save_analysis",
        id=recording,
        summary="ملخص قصير",
        goals=[{"text": "Ship this week"}],
        decisions=[{"text": "Send it Thursday", "at": "01:05"}],
        tasks=[{"text": "Send the report", "assignee": "Ahmed", "due": "Thursday", "at": "01:05"}],
    )
    reply = client.get(f"/v1/sessions/{recording}/export", headers=user.headers)
    assert reply.headers["content-type"].startswith("text/markdown")
    text = reply.text
    for part in (
        "# Weekly sync",
        "## Summary\n\nملخص قصير",
        "## Goals\n\n- Ship this week",
        "- Send it Thursday (01:05)",
        "- [ ] Send the report (Ahmed, Thursday) (01:05)",
        f"`01:05` {LINE}",
    ):
        assert part in text
    other = sign_in()
    assert client.get(f"/v1/sessions/{recording}/export", headers=other.headers).status_code == 404


def test_the_webhook_is_told_about_an_analysis_and_only_public_addresses_are_called(
    client, user, sign_in, recording, monkeypatch
):
    hook = f"/v1/workspaces/{user.business}/webhook"
    assert client.get(hook, headers=user.headers).status_code == 404
    for bad in ("http://example.com/x", "https://127.0.0.1/x", "https://localhost/x", "ftp://x"):
        assert client.put(hook, headers=user.headers, json={"url": bad}).status_code == 422, bad
    other = sign_in()

    monkeypatch.setattr(webhooks, "check_address", lambda url: None)
    address = "https://hooks.example.com/memora"
    assert client.put(hook, headers=other.headers, json={"url": address}).status_code == 404
    secret = client.put(hook, headers=user.headers, json={"url": address}).json()["secret"]
    shown = client.get(hook, headers=user.headers).json()
    assert shown["url"] == address and shown["secret"] is None, "the secret is shown only once"

    assistant(client, user)("save_analysis", id=recording, summary="s", tasks=[{"text": "t"}])
    with as_nobody() as conn:
        queued = conn.execute(
            "SELECT args FROM procrastinate_jobs WHERE task_name = 'deliver_webhook'"
            " AND args->>'session_id' = %s",
            [recording],
        ).fetchall()
    assert [j["args"]["event"] for j in queued] == ["analysis.saved"]

    sent = {}

    def post(url, content, headers, **_):
        sent.update(url=url, body=content, headers=headers)
        return httpx.Response(200)

    monkeypatch.setattr(httpx, "post", post)
    assert webhooks.deliver(UUID(user.id), UUID(recording), "analysis.saved") == "200"
    body = json.loads(sent["body"])
    assert (sent["url"], body["event"]) == (address, "analysis.saved")
    assert body["recording"]["tasks"][0]["text"] == "t" and "# Weekly sync" in body["markdown"]
    assert sent["headers"]["X-Memora-Signature"] == webhooks.sign(secret, sent["body"])
    assert client.get(hook, headers=user.headers).json()["last_status"] == "analysis.saved: 200"

    assert client.delete(hook, headers=user.headers).status_code == 204
    assert webhooks.deliver(UUID(user.id), UUID(recording), "analysis.saved") is None


def test_owners_are_never_guessed_and_a_digest_reaches_the_app(client, user, sign_in, recording):
    tool = assistant(client, user)
    tools = client.post(
        "/mcp",
        headers={"Authorization": "Bearer x"},
        json={"jsonrpc": "2.0", "id": 1, "method": "tools/list"},
    )
    assert tools.status_code == 401
    tool("save_analysis", id=recording, summary="s", tasks=[{"text": "Send it"}])
    week = json.loads(tool("overview", recorded_from="2026-12-28", recorded_to="2026-12-31")[0])
    assert [r["name"] for r in week["recordings"]] == ["Weekly sync"]
    assert week["recordings"][0]["tasks"] == [
        {"text": "Send it", "assignee": None, "due": None, "done": False, "at": None}
    ]
    assert "transcript" not in week["recordings"][0] or week["recordings"][0]["transcript"] == []
    assert json.loads(tool("overview", recorded_to="2026-12-01")[0])["recordings"] == []

    said, failed = tool(
        "save_digest", period_start="2026-12-25", period_end="2026-12-31", text="الأسبوع ده"
    )
    assert not failed, said
    tool("save_digest", period_start="2026-12-25", period_end="2026-12-31", text="نسخة تانية")
    assert tool("save_digest", period_start="2026-12-31", period_end="2026-12-25", text="x")[1]
    shown = client.get("/v1/digests", headers=user.headers, params={"workspace_id": user.business})
    assert [(d["period_start"], d["body"]) for d in shown.json()] == [("2026-12-25", "نسخة تانية")]
    other = sign_in()
    theirs = client.get(
        "/v1/digests", headers=other.headers, params={"workspace_id": user.business}
    )
    assert theirs.json() == []
