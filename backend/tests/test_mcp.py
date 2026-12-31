"""The MCP server: per person, opened only by an assistant's own token, writes only its analysis."""

import base64
import hashlib
from urllib.parse import parse_qs, urlsplit

import pytest
from fastapi.testclient import TestClient

from memora import auth
from memora.db import as_user


@pytest.fixture
def assistant(client, sign_in):
    """A new user with one transcribed recording, and a function that calls their MCP server."""
    user = sign_in()
    email = client.get("/v1/me", headers=user.headers).json()["email"]
    headers = {"Authorization": f"Bearer {auth.sign_in(f'dev|{email}', email, kind='mcp')}"}

    def call(method, **params):
        reply = client.post(
            "/mcp",
            headers=headers,
            json={"jsonrpc": "2.0", "id": 1, "method": method, "params": params},
        )
        assert reply.status_code == 200, reply.text
        return reply.json()["result"]

    def tool(tool_name, /, **arguments):
        result = call("tools/call", name=tool_name, arguments=arguments)
        return result["content"][0]["text"], result["isError"]

    user.call, user.tool, user.mcp_headers = call, tool, headers
    return user


@pytest.fixture
def recording(assistant, new_session):
    session_id = new_session(assistant)
    with as_user(assistant.id) as conn:
        conn.execute(
            "UPDATE sessions SET status = 'ready', title = 'Weekly sync' WHERE id = %s",
            [session_id],
        )
        for table in ("segments", "chunks"):
            conn.execute(
                f"INSERT INTO {table} (session_id, workspace_id, start_ms, end_ms, body)"
                " VALUES (%s, %s, 65000, 70000, %s)",
                [session_id, assistant.business, "أحمد هيبعت الـ report يوم الخميس"],
            )
    return session_id


def test_only_an_assistant_token_opens_it(client, assistant):
    hello = {"jsonrpc": "2.0", "id": 1, "method": "tools/list"}
    assert client.post("/mcp", json=hello).status_code == 401
    assert client.post("/mcp", json=hello, headers=assistant.headers).status_code == 401
    assert client.get("/v1/me", headers=assistant.mcp_headers).status_code == 401


def test_handshake_and_tool_list(client, assistant):
    hello = assistant.call("initialize", protocolVersion="2025-06-18", capabilities={})
    assert hello["protocolVersion"] == "2025-06-18" and "tools" in hello["capabilities"]
    note = {"jsonrpc": "2.0", "method": "notifications/initialized"}
    assert client.post("/mcp", json=note, headers=assistant.mcp_headers).status_code == 202
    assert [t["name"] for t in assistant.call("tools/list")["tools"]] == [
        "list_folders",
        "list_recordings",
        "search",
        "fetch",
        "save_analysis",
        "overview",
        "save_digest",
    ]


def test_transcripts_can_be_listed_searched_and_fetched(assistant, recording):
    listed, failed = assistant.tool("list_recordings")
    assert recording in listed and not failed
    assert recording not in assistant.tool("list_recordings", workspace="personal")[0]
    assert recording in assistant.tool("list_recordings", name="weekly")[0]
    assert assistant.tool("list_recordings", name="budget review")[0] == "[]"
    found, _ = assistant.tool("search", query="report")
    assert recording in found and '"at": "01:05"' in found
    transcript, _ = assistant.tool("fetch", id=recording)
    assert "[01:05] أحمد هيبعت الـ report يوم الخميس" in transcript


def test_another_persons_transcripts_stay_hidden(client, sign_in, assistant, recording):
    other = sign_in()
    email = client.get("/v1/me", headers=other.headers).json()["email"]
    headers = {"Authorization": f"Bearer {auth.sign_in(f'dev|{email}', email, kind='mcp')}"}

    def tool(name, **arguments):
        body = {"jsonrpc": "2.0", "id": 1, "method": "tools/call"}
        body["params"] = {"name": name, "arguments": arguments}
        return client.post("/mcp", headers=headers, json=body).json()["result"]

    assert tool("list_recordings")["content"][0]["text"] == "[]"
    assert tool("search", query="report")["content"][0]["text"] == "[]"
    assert tool("fetch", id=recording)["isError"]


def test_bad_requests_get_a_plain_error(assistant):
    assert assistant.tool("fetch", id="not-an-id")[1]
    assert assistant.tool("search", query=" ")[1]
    assert assistant.tool("delete_everything")[1]


def test_a_saved_analysis_shows_in_the_app_and_can_be_replaced(client, assistant, recording):
    said, failed = assistant.tool(
        "save_analysis",
        id=recording,
        summary="أحمد هيبعت الـ report.",
        goals=[{"text": "التقرير يوصل قبل الأسبوع الجاي", "at": "01:05"}],
        tasks=[{"text": "يبعت الـ report", "assignee": "أحمد", "due": "يوم الخميس", "at": "01:05"}],
        decisions=[{"text": "التقرير يتبعت الخميس"}],
    )
    assert not failed, said
    seen = client.get(f"/v1/sessions/{recording}", headers=assistant.headers).json()
    assert (seen["title"], seen["summary"]) == ("Weekly sync", "أحمد هيبعت الـ report.")
    assert [(d["body"], d["start_ms"]) for d in seen["decisions"]] == [
        ("التقرير يتبعت الخميس", None)
    ]
    assert [(g["body"], g["start_ms"]) for g in seen["goals"]] == [
        ("التقرير يوصل قبل الأسبوع الجاي", 65000)
    ]
    task = seen["tasks"][0]
    assert (task["assignee"], task["due_text"], task["start_ms"]) == ("أحمد", "يوم الخميس", 65000)

    listed = client.get(
        "/v1/tasks", headers=assistant.headers, params={"workspace_id": assistant.business}
    ).json()
    assert [t["id"] for t in listed] == [task["id"]] and not listed[0]["done"]
    ticked = client.patch(f"/v1/tasks/{task['id']}", headers=assistant.headers, json={"done": True})
    assert ticked.status_code == 204
    assert '"analysed": true' in assistant.tool("list_recordings")[0]

    assistant.tool("save_analysis", id=recording, summary="نسخة تانية")
    seen = client.get(f"/v1/sessions/{recording}", headers=assistant.headers).json()
    assert (seen["summary"], seen["tasks"], seen["goals"]) == ("نسخة تانية", [], [])


def test_a_bad_analysis_saves_nothing(client, assistant, recording, new_session):
    assert assistant.tool("save_analysis", id=recording, summary="ok", tasks=[{"at": "01:05"}])[1]
    assert assistant.tool(
        "save_analysis", id=recording, summary="ok", tasks=[{"text": "x", "at": "soon"}]
    )[1]
    assert assistant.tool("save_analysis", id=new_session(assistant), summary="no transcript")[1]
    seen = client.get(f"/v1/sessions/{recording}", headers=assistant.headers).json()
    assert seen["summary"] is None and seen["tasks"] == []


def test_another_person_cannot_save_or_tick(client, sign_in, assistant, recording):
    assistant.tool("save_analysis", id=recording, summary="s", tasks=[{"text": "t"}])
    task = client.get(f"/v1/sessions/{recording}", headers=assistant.headers).json()["tasks"][0]
    other = sign_in()
    reply = client.patch(f"/v1/tasks/{task['id']}", headers=other.headers, json={"done": True})
    assert reply.status_code == 404
    email = client.get("/v1/me", headers=other.headers).json()["email"]
    headers = {"Authorization": f"Bearer {auth.sign_in(f'dev|{email}', email, kind='mcp')}"}
    body = {"jsonrpc": "2.0", "id": 1, "method": "tools/call"}
    body["params"] = {"name": "save_analysis", "arguments": {"id": recording, "summary": "mine"}}
    assert client.post("/mcp", headers=headers, json=body).json()["result"]["isError"]


CALLBACK = "https://claude.ai/api/mcp/auth_callback"


def test_claude_can_sign_in_with_a_code_from_the_app(client, user, recording):
    from memora.api import create_public_app

    public = TestClient(create_public_app(), follow_redirects=False)
    assert public.post("/v1/auth/dev", json={"email": "a@example.com"}).status_code == 404
    refused = public.post("/mcp", json={"jsonrpc": "2.0", "id": 1, "method": "tools/list"})
    where = refused.headers["www-authenticate"].split('resource_metadata="')[1].rstrip('"')
    issuer = public.get(urlsplit(where).path).json()["authorization_servers"][0]
    endpoints = public.get("/.well-known/oauth-authorization-server").json()
    assert endpoints["issuer"] == issuer

    evil = public.post("/register", json={"redirect_uris": ["https://evil.example/cb"]})
    assert evil.status_code == 400
    app = public.post("/register", json={"redirect_uris": [CALLBACK], "client_name": "Claude"})
    verifier = "v" * 50
    challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).rstrip(b"=")
    asked = {
        "client_id": app.json()["client_id"],
        "redirect_uri": CALLBACK,
        "code_challenge": challenge.decode(),
        "state": "xyz",
    }
    assert "Connect MEMORA" in public.get("/authorize", params=asked).text
    assert (
        public.get(
            "/authorize", params=asked | {"redirect_uri": "https://evil.example/cb"}
        ).status_code
        == 400
    )
    assert public.post("/authorize", data=asked | {"code": "AAAAA-AAAAA"}).status_code == 401

    code = client.post("/v1/assistant-code", headers=user.headers).json()["code"]
    bearer = {"Authorization": f"Bearer {code}"}
    assert client.post("/mcp", headers=bearer, json={}).status_code == 401
    back = public.post("/authorize", data=asked | {"code": code.lower()})
    assert back.status_code == 302 and back.headers["location"].startswith(CALLBACK + "?")
    answer = parse_qs(urlsplit(back.headers["location"]).query)
    assert answer["state"] == ["xyz"]
    assert public.post("/authorize", data=asked | {"code": code}).status_code == 401, "used twice"

    swap = {
        "grant_type": "authorization_code",
        "code": answer["code"][0],
        "client_id": asked["client_id"],
        "redirect_uri": CALLBACK,
    }
    assert public.post("/token", data=swap | {"code_verifier": "wrong"}).status_code == 400
    assert public.post("/token", data=swap | {"code_verifier": verifier}).status_code == 400, "gone"

    code = client.post("/v1/assistant-code", headers=user.headers).json()["code"]
    back = public.post("/authorize", data=asked | {"code": code})
    swap["code"] = parse_qs(urlsplit(back.headers["location"]).query)["code"][0]
    token = public.post("/token", data=swap | {"code_verifier": verifier}).json()["access_token"]
    listed = public.post(
        "/mcp",
        headers={"Authorization": f"Bearer {token}"},
        json={"jsonrpc": "2.0", "id": 1, "method": "tools/list"},
    )
    assert listed.status_code == 200


def test_folders_dates_and_names_narrow_the_recordings(client, sign_in, assistant, recording):
    new = {"workspace_id": assistant.business, "name": "Nations of Sky"}
    folder = client.post("/v1/folders", headers=assistant.headers, json=new)
    assert folder.status_code == 201
    assert client.post("/v1/folders", headers=assistant.headers, json=new).status_code == 409
    folder_id = folder.json()["id"]
    moved = client.patch(
        f"/v1/sessions/{recording}", headers=assistant.headers, json={"folder_id": folder_id}
    )
    assert moved.json()["folder_id"] == folder_id and moved.json()["title"] == "Weekly sync"

    def listed(**params):
        params["workspace_id"] = assistant.business
        return [
            s["id"]
            for s in client.get("/v1/sessions", headers=assistant.headers, params=params).json()
        ]

    assert listed(folder_id=folder_id) == [recording]
    assert listed(name="weekly") == [recording] and listed(name="budget") == []
    assert listed(recorded_from="2026-12-30T00:00:00Z", recorded_to="2026-12-31T00:00:00Z") == [
        recording
    ]
    assert listed(recorded_from="2026-12-31T00:00:00Z") == []
    folders = client.get(
        "/v1/folders", headers=assistant.headers, params={"workspace_id": assistant.business}
    ).json()
    assert [(f["name"], f["recordings"]) for f in folders] == [("Nations of Sky", 1)]

    assert '"recordings": 1' in assistant.tool("list_folders")[0]
    assert recording in assistant.tool("list_recordings", folder="nations of sky")[0]
    assert assistant.tool("list_recordings", folder="Someone else")[0] == "[]"
    assert (
        recording
        in assistant.tool("list_recordings", recorded_from="2026-12-30", recorded_to="2026-12-30")[
            0
        ]
    )
    assert assistant.tool("list_recordings", recorded_to="2026-12-29")[0] == "[]"
    assert assistant.tool("search", query="report", folder="Someone else")[0] == "[]"
    assert assistant.tool("list_recordings", recorded_from="yesterday")[1]

    other = sign_in()
    theirs = client.post(
        "/v1/folders", headers=other.headers, json={"workspace_id": other.business, "name": "X"}
    ).json()["id"]
    stolen = client.patch(
        f"/v1/sessions/{recording}", headers=assistant.headers, json={"folder_id": theirs}
    )
    assert stolen.status_code == 404
    assert client.delete(f"/v1/folders/{folder_id}", headers=other.headers).status_code == 404
    intruder = {"workspace_id": assistant.business, "name": "Y"}
    assert client.post("/v1/folders", headers=other.headers, json=intruder).status_code == 404

    assert client.delete(f"/v1/folders/{folder_id}", headers=assistant.headers).status_code == 204
    kept = client.get(f"/v1/sessions/{recording}", headers=assistant.headers).json()
    assert kept["folder_id"] is None and kept["title"] == "Weekly sync"
