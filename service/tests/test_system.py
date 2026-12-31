from fastmcp import Client

from homelab.server import build_server
from tests.support import make_deps


async def test_ping_returns_a_typed_pong():
    async with Client(build_server(make_deps())) as client:
        result = await client.call_tool("system_ping", {})

    assert result.structured_content == {"pong": True}
    assert result.data.pong is True


async def test_every_tool_carries_annotations_and_reads_are_marked_read_only():
    async with Client(build_server(make_deps())) as client:
        tools = {tool.name: tool for tool in await client.list_tools()}

    assert tools, "no tools listed"
    assert all(tool.annotations is not None for tool in tools.values())
    ping = tools["system_ping"].annotations
    assert ping is not None
    assert ping.read_only_hint is True
