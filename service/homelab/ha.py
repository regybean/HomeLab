"""HA's full `/api/mcp` (admin, ADR 0001) re-exposed as-is: every HA tool, unprefixed."""

import json
import sys
from collections.abc import Awaitable, Callable, Sequence

from fastmcp.server.providers.proxy import ProxyClient, ProxyProvider
from fastmcp.server.transforms import GetToolNext, Transform
from fastmcp.tools import Tool
from fastmcp.utilities.versions import VersionSpec

from homelab.deps import Deps
from homelab.domain import domain

type OwnNames = Callable[[], Awaitable[set[str]]]


class YieldToOwnTools(Transform):
    """HA tools change at runtime and HA may be down at startup, so clashes with the Gateway's
    own tool names are caught on every list: the HA tool is hidden and one JSON line is logged."""

    def __init__(self, own_names: OwnNames):
        self.own_names = own_names

    async def list_tools(self, tools: Sequence[Tool]):
        own = await self.own_names()
        if clashes := sorted(tool.name for tool in tools if tool.name in own):
            print(json.dumps({"event": "ha_tool_collision", "tools": clashes}), file=sys.stdout, flush=True)
        return [tool for tool in tools if tool.name not in own]

    async def get_tool(self, name: str, call_next: GetToolNext, *, version: VersionSpec | None = None):
        if name in await self.own_names():
            return None
        return await call_next(name, version=version)


def build(deps: Deps, own_names: OwnNames):
    server = domain("ha")
    # forward_incoming_headers=False: the caller's Gateway token must never reach HA.
    # cache_ttl=0: a new HA script shows up on the next tool list.
    proxy = ProxyProvider(lambda: ProxyClient(deps.ha, forward_incoming_headers=False), cache_ttl=0)
    proxy.add_transform(YieldToOwnTools(own_names))
    server.add_provider(proxy)
    return server
