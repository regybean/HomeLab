import json

import pytest
from fastmcp import Client
from fastmcp.exceptions import ToolError
from starlette.testclient import TestClient

from homelab.annotations import READ
from homelab.asgi import create_app
from homelab.domain import domain
from homelab.server import build_server
from tests.support import APP_TOKEN, make_deps


def call_lines(out):
    lines = [json.loads(line) for line in out.splitlines() if line.startswith("{")]
    return [line for line in lines if line.get("event") == "tool_call"]


async def test_each_call_writes_exactly_one_json_line(capsys):
    async with Client(build_server(make_deps())) as client:
        await client.call_tool("system_ping", {})
        await client.call_tool("system_ping", {})

    lines = call_lines(capsys.readouterr().out)
    assert len(lines) == 2
    assert lines[0]["tool"] == "system_ping"
    assert lines[0]["outcome"] == "ok"
    assert "client_id" in lines[0]
    assert isinstance(lines[0]["duration_ms"], float)


async def test_a_failed_call_writes_one_line_marked_failed(capsys):
    async def boom() -> int:
        """Fails."""
        raise RuntimeError("secret detail")

    def faulty(_deps):
        server = domain("faulty")
        server.tool(boom, annotations=READ)
        return server

    async with Client(build_server(make_deps(), domains={"faulty": faulty})) as client:
        with pytest.raises(ToolError):
            await client.call_tool("faulty_boom", {})

    [line] = call_lines(capsys.readouterr().out)
    assert line["outcome"] == "failed"
    assert "secret detail" not in json.dumps(line)


def test_the_line_names_the_calling_client(capsys):
    call = {"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "system_ping", "arguments": {}}}
    headers = {"Accept": "application/json, text/event-stream", "Authorization": f"Bearer {APP_TOKEN}"}

    with TestClient(create_app(make_deps())) as client:
        response = client.post("/mcp", json=call, headers=headers)

    assert response.status_code == 200
    [line] = call_lines(capsys.readouterr().out)
    assert line["client_id"] == "app"
