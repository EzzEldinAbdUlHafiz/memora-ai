"""Sign-in with an email and a password."""

from uuid import uuid4

import psycopg
import pytest

from memora import passwords
from memora.db import pool

PASSWORD = "correct horse battery"


@pytest.fixture
def email() -> str:
    return f"{uuid4()}@example.com"


def post(client, path: str, email: str, password: str = PASSWORD):
    return client.post(f"/v1/auth/{path}", json={"email": email, "password": password})


def me(client, reply) -> dict:
    headers = {"Authorization": f"Bearer {reply.json()['access_token']}"}
    return client.get("/v1/me", headers=headers).json()


def test_an_account_can_be_made_and_signed_in_to(client, email):
    made = post(client, "register", email)
    assert made.status_code == 201
    assert {w["kind"] for w in me(client, made)["workspaces"]} == {"personal", "business"}
    back = post(client, "login", f"  {email.upper()} ")
    assert back.status_code == 200
    assert me(client, back)["id"] == me(client, made)["id"]


def test_a_wrong_password_and_an_unknown_email_get_the_same_answer(client, email):
    post(client, "register", email)
    wrong = post(client, "login", email, "not the password")
    unknown = post(client, "login", f"{uuid4()}@example.com")
    assert wrong.status_code == unknown.status_code == 401
    assert wrong.json() == unknown.json() == {"detail": "wrong_email_or_password"}


def test_registering_again_neither_signs_in_nor_changes_the_password(client, email):
    post(client, "register", email)
    again = post(client, "register", email, "a different password")
    assert (again.status_code, again.json()) == (409, {"detail": "email_taken"})
    assert post(client, "login", email, "a different password").status_code == 401
    assert post(client, "login", email).status_code == 200


def test_registering_does_not_open_a_test_or_google_account_with_that_email(client, email):
    test = client.post("/v1/auth/dev", json={"email": email})
    assert post(client, "login", email).status_code == 401
    assert me(client, post(client, "register", email))["id"] != me(client, test)["id"]


@pytest.mark.parametrize(
    ("email", "password"),
    [("no-at-sign", PASSWORD), ("a@b@c", PASSWORD), ("a b@c", PASSWORD), ("a@b.c", "short")],
)
def test_bad_emails_and_short_passwords_are_refused(client, email, password):
    assert post(client, "register", email, password).status_code == 422


def test_guessing_is_stopped_even_for_the_right_password(client, email):
    post(client, "register", email)
    for _ in range(passwords.TRIES_PER_EMAIL):
        assert post(client, "login", email, "a wrong guess").status_code == 401
    assert post(client, "login", email).status_code == 429
    assert post(client, "login", f"{uuid4()}@example.com").status_code == 401  # others still can


def test_one_client_cannot_try_many_emails(client, monkeypatch):
    monkeypatch.setattr(passwords, "TRIES_PER_CLIENT", 3)
    codes = [post(client, "login", f"{uuid4()}@example.com").status_code for _ in range(4)]
    assert codes == [401, 401, 401, 429]


def test_passwords_are_hashed_and_the_app_role_cannot_list_them(client, email):
    post(client, "register", email)
    stored = passwords.account(email)["hash"]
    assert PASSWORD not in stored
    assert passwords.hash_password(PASSWORD) != stored  # salted
    with pytest.raises(psycopg.errors.InsufficientPrivilege), pool().connection() as conn:
        conn.execute("SELECT * FROM app.passwords")


def test_deleting_the_account_frees_the_email(client, email):
    made = post(client, "register", email)
    headers = {"Authorization": f"Bearer {made.json()['access_token']}"}
    assert client.delete("/v1/me", headers=headers).status_code == 204
    assert post(client, "login", email).status_code == 401
    assert post(client, "register", email).status_code == 201


def test_the_test_sign_in_is_refused_through_a_tunnel(client, email):
    for header in ("X-Forwarded-For", "CF-Connecting-IP", "Forwarded"):
        reply = client.post("/v1/auth/dev", json={"email": email}, headers={header: "203.0.113.9"})
        assert reply.status_code == 403


def test_the_assistants_public_address_has_no_app_sign_in():
    from fastapi.testclient import TestClient

    from memora.api import create_public_app

    public = TestClient(create_public_app())
    assert post(public, "login", "a@example.com").status_code == 404
    assert post(public, "register", "a@example.com").status_code == 404
