"""The Gateway proxies HA's MCP server unprefixed. A fake in-memory upstream stands in for HA."""

import pytest
from fastmcp import Client, FastMCP
from fastmcp.client.transports import StreamableHttpTransport
from fastmcp.exceptions import ToolError

from homelab.server import build_server
from tests.support import make_deps


def fake_ha():
    ha = FastMCP("fake-ha")

    @ha.tool
    def intent__HassTurnOn(name: str) -> str:  # noqa: N802  # HA's own tool name
        """Turn on a device."""
        return f"turned on {name}"

    return ha


async def tool_names(server):
    async with Client(server) as client:
        return {tool.name for tool in await client.list_tools()}


async def test_proxied_tools_are_unprefixed_next_to_prefixed_own_tools():
    names = await tool_names(build_server(make_deps(ha=fake_ha())))

    assert {"intent__HassTurnOn", "system_ping"} <= names


async def test_a_proxied_call_reaches_the_upstream():
    async with Client(build_server(make_deps(ha=fake_ha()))) as client:
        result = await client.call_tool("intent__HassTurnOn", {"name": "desk lamp"})

    assert result.data == "turned on desk lamp"


async def test_a_tool_added_upstream_shows_on_the_next_list_without_a_rebuild():
    ha = fake_ha()
    server = build_server(make_deps(ha=ha))
    async with Client(server) as client:
        assert "script__desk_on" not in {tool.name for tool in await client.list_tools()}

        @ha.tool
        def script__desk_on() -> str:
            """New HA script."""
            return "ok"

        assert "script__desk_on" in {tool.name for tool in await client.list_tools()}


async def test_a_proxied_tool_colliding_with_an_own_tool_fails_at_startup():
    ha = FastMCP("fake-ha")

    @ha.tool
    def system_ping() -> str:
        """Same name as the Gateway's own ping."""
        return "upstream"

    with pytest.raises(Exception, match="system_ping"):
        async with Client(build_server(make_deps(ha=ha))):
            pass


def unreachable_ha():
    return StreamableHttpTransport("http://127.0.0.1:9/api/mcp", auth="ha-token")


async def test_own_tools_keep_working_while_ha_is_down():
    async with Client(build_server(make_deps(ha=unreachable_ha()))) as client:
        names = {tool.name for tool in await client.list_tools()}
        result = await client.call_tool("system_ping", {})

    assert "system_ping" in names
    assert result.data.pong is True


async def test_only_proxied_calls_fail_while_ha_is_down():
    async with Client(build_server(make_deps(ha=unreachable_ha()))) as client:
        with pytest.raises(ToolError):
            await client.call_tool("intent__HassTurnOn", {"name": "desk lamp"})
