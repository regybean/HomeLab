import pytest
from starlette.testclient import TestClient

from homelab.asgi import create_app
from tests.support import APP_TOKEN, CC_TOKEN, make_deps

INIT = {
    "jsonrpc": "2.0",
    "id": 1,
    "method": "initialize",
    "params": {
        "protocolVersion": "2025-06-18",
        "capabilities": {},
        "clientInfo": {"name": "test", "version": "0"},
    },
}
HEADERS = {"Accept": "application/json, text/event-stream"}


@pytest.fixture
def client():
    with TestClient(create_app(make_deps())) as c:
        yield c


@pytest.mark.parametrize("auth", [None, "Bearer wrong"])
def test_mcp_rejects_missing_or_wrong_token(client, auth):
    headers = HEADERS | ({"Authorization": auth} if auth else {})
    assert client.post("/mcp", json=INIT, headers=headers).status_code == 401


@pytest.mark.parametrize("token", [APP_TOKEN, CC_TOKEN])
def test_mcp_accepts_each_client_token(client, token):
    headers = HEADERS | {"Authorization": f"Bearer {token}"}
    assert client.post("/mcp", json=INIT, headers=headers).status_code == 200


def test_health_is_ok_without_a_token(client):
    response = client.get("/health")

    assert response.status_code == 200
    assert response.json() == {"status": "ok"}
