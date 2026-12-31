import pytest
from fastmcp import Client
from fastmcp.exceptions import ToolError

from homelab.annotations import READ
from homelab.domain import domain
from homelab.errors import DomainError
from homelab.server import build_server
from tests.support import make_deps


class LampOfflineError(DomainError):
    pass


async def boom() -> int:
    """Fails with an internal error."""
    raise RuntimeError("secret detail")


async def lamp() -> int:
    """Fails with a domain error."""
    raise LampOfflineError("the desk lamp is offline")


def faulty(_deps):
    server = domain("faulty")
    server.tool(boom, annotations=READ)
    server.tool(lamp, annotations=READ)
    return server


async def call_and_fail(name):
    async with Client(build_server(make_deps(), domains={"faulty": faulty})) as client:
        with pytest.raises(ToolError) as caught:
            await client.call_tool(name, {})
    return str(caught.value)


async def test_internal_errors_are_masked():
    message = await call_and_fail("faulty_boom")

    assert "secret detail" not in message


async def test_domain_errors_reach_the_client():
    assert "the desk lamp is offline" in await call_and_fail("faulty_lamp")


def test_a_duplicate_tool_name_in_a_domain_fails_at_build_time():
    def twice(_deps):
        server = domain("twice")
        server.tool(boom, annotations=READ)
        server.tool(boom, annotations=READ)
        return server

    with pytest.raises(ValueError, match="already exists"):
        build_server(make_deps(), domains={"twice": twice})


async def test_tool_names_colliding_across_domains_fail_at_startup():
    async def b_c() -> int:
        """Exposed as a_b_c."""
        return 1

    async def c() -> int:
        """Also exposed as a_b_c."""
        return 2

    def short(_deps):
        server = domain("a")
        server.tool(b_c, annotations=READ)
        return server

    def long(_deps):
        server = domain("a_b")
        server.tool(c, annotations=READ)
        return server

    server = build_server(make_deps(), domains={"a": short, "a_b": long})
    with pytest.raises(Exception, match="a_b_c"):
        async with Client(server):
            pass


async def test_a_reply_over_the_cap_is_refused_not_truncated():
    async def huge() -> str:
        """Returns too much."""
        return "x" * 5_000

    def chatty(_deps):
        server = domain("chatty")
        server.tool(huge, annotations=READ)
        return server

    async with Client(build_server(make_deps(max_response_bytes=1_000), domains={"chatty": chatty})) as client:
        with pytest.raises(ToolError, match="over the 1000 byte cap"):
            await client.call_tool("chatty_huge", {})


async def test_the_cap_keeps_output_schemas():
    async with Client(build_server(make_deps())) as client:
        [ping] = [tool for tool in await client.list_tools() if tool.name == "system_ping"]

    assert ping.output_schema is not None
