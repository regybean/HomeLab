"""HA's full `/api/mcp` (admin, ADR 0001) re-exposed as-is: every HA tool, unprefixed."""

from fastmcp.server.providers.proxy import ProxyClient, ProxyProvider

from homelab.deps import Deps
from homelab.domain import domain


def build(deps: Deps):
    server = domain("ha")
    # forward_incoming_headers=False: the caller's Gateway token must never reach HA.
    # cache_ttl=0: a new HA script shows up on the next tool list.
    server.add_provider(
        ProxyProvider(lambda: ProxyClient(deps.ha, forward_incoming_headers=False), cache_ttl=0),
    )
    return server
