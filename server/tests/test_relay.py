import pytest
from fastapi.testclient import TestClient

from app.main import app
from app.routes import store


@pytest.fixture(autouse=True)
def _clear_store():
    """Reset the in-memory store between tests."""
    store._messages.clear()
    yield
    store._messages.clear()


@pytest.fixture()
def client():
    return TestClient(app)


VALID_MESSAGE = {
    "id": "msg-001",
    "from": "alice",
    "to": "bob",
    "nonce": "dW5pcXVlLW5vbmNl",
    "ciphertext": "ZW5jcnlwdGVkLWRhdGE=",
    "timestamp": "2026-04-20T12:00:00Z",
}


# --- Health ---


def test_health(client):
    resp = client.get("/health")
    assert resp.status_code == 200
    assert resp.json() == {"status": "ok"}


# --- Storing messages ---


def test_post_valid_message(client):
    resp = client.post("/messages", json=VALID_MESSAGE)
    assert resp.status_code == 201
    body = resp.json()
    assert body["status"] == "stored"
    assert body["id"] == "msg-001"


def test_post_message_without_timestamp(client):
    """Timestamp is optional — server should default it."""
    msg = {k: v for k, v in VALID_MESSAGE.items() if k != "timestamp"}
    resp = client.post("/messages", json=msg)
    assert resp.status_code == 201


# --- Retrieving messages ---


def test_get_messages_for_recipient(client):
    client.post("/messages", json=VALID_MESSAGE)
    resp = client.get("/messages/bob")
    assert resp.status_code == 200
    messages = resp.json()
    assert len(messages) == 1
    assert messages[0]["from"] == "alice"
    assert messages[0]["to"] == "bob"
    assert messages[0]["nonce"] == VALID_MESSAGE["nonce"]
    assert messages[0]["ciphertext"] == VALID_MESSAGE["ciphertext"]


def test_get_messages_empty_recipient(client):
    resp = client.get("/messages/nobody")
    assert resp.status_code == 200
    assert resp.json() == []


def test_multiple_messages_same_recipient(client):
    msg2 = {**VALID_MESSAGE, "id": "msg-002", "nonce": "MDEyMzQ1Njc4OWFi"}
    client.post("/messages", json=VALID_MESSAGE)
    client.post("/messages", json=msg2)
    resp = client.get("/messages/bob")
    assert len(resp.json()) == 2


def test_get_messages_is_non_destructive(client):
    client.post("/messages", json=VALID_MESSAGE)

    first = client.get("/messages/bob")
    second = client.get("/messages/bob")

    assert first.status_code == 200
    assert second.status_code == 200
    assert first.json() == second.json()


def test_debug_messages_returns_ciphertext_only_envelopes(client):
    msg2 = {
        **VALID_MESSAGE,
        "id": "msg-002",
        "to": "charlie",
        "nonce": "MDEyMzQ1Njc4OWFi",
    }
    client.post("/messages", json=VALID_MESSAGE)
    client.post("/messages", json=msg2)

    resp = client.get("/debug/messages")

    assert resp.status_code == 200
    messages = resp.json()
    assert {m["id"] for m in messages} == {"msg-001", "msg-002"}
    for message in messages:
        assert set(message) == {"id", "from", "to", "nonce", "ciphertext", "timestamp"}
        assert "plaintext" not in message
        assert "pairing_seed" not in message
        assert "message_key" not in message


# --- Rejecting malformed messages ---


@pytest.mark.parametrize(
    "field",
    ["id", "from", "to", "nonce", "ciphertext"],
)
def test_reject_missing_required_field(client, field):
    msg = {k: v for k, v in VALID_MESSAGE.items() if k != field}
    resp = client.post("/messages", json=msg)
    assert resp.status_code == 422


@pytest.mark.parametrize(
    "field",
    ["id", "from", "to", "nonce", "ciphertext"],
)
def test_reject_empty_required_field(client, field):
    msg = {**VALID_MESSAGE, field: ""}
    resp = client.post("/messages", json=msg)
    assert resp.status_code == 422


def test_reject_empty_body(client):
    resp = client.post("/messages", json={})
    assert resp.status_code == 422


# --- Rejecting secret material ---


@pytest.mark.parametrize(
    "field",
    ["plaintext", "pairing_seed", "message_key", "derived_key"],
)
def test_reject_secret_or_plaintext_fields(client, field):
    msg_with_extra = {**VALID_MESSAGE, field: "hello bob"}
    resp = client.post("/messages", json=msg_with_extra)
    assert resp.status_code == 422


def test_reject_invalid_base64_nonce(client):
    msg = {**VALID_MESSAGE, "nonce": "not base64"}
    resp = client.post("/messages", json=msg)
    assert resp.status_code == 422


def test_reject_wrong_nonce_length(client):
    msg = {**VALID_MESSAGE, "nonce": "c2hvcnQ="}
    resp = client.post("/messages", json=msg)
    assert resp.status_code == 422


def test_reject_invalid_base64_ciphertext(client):
    msg = {**VALID_MESSAGE, "ciphertext": "not base64"}
    resp = client.post("/messages", json=msg)
    assert resp.status_code == 422
