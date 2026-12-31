from collections import Counter
from collections.abc import Callable, Mapping
from contextlib import asynccontextmanager

from fastmcp import FastMCP
from fastmcp.server.auth.providers.jwt import StaticTokenVerifier

from homelab import ha, system
from homelab.call_log import CallLog
from homelab.deps import Deps
from homelab.errors import DomainErrors
from homelab.health import add_health_route
from homelab.response_cap import ResponseCap
from homelab.settings import Settings

type SubServerFactory = Callable[[Deps], FastMCP]

# namespace -> sub-server factory; tool `ping` in `system` is exposed as `system_ping`.
DOMAINS: Mapping[str, SubServerFactory] = {"system": system.build}


def _auth(settings: Settings):
    return StaticTokenVerifier(
        tokens={
            settings.app_token.get_secret_value(): {"client_id": "app", "scopes": []},
            settings.cc_token.get_secret_value(): {"client_id": "cc", "scopes": []},
        }
    )


def _exposed(namespace: str, tool: str):
    return f"{namespace}_{tool}" if namespace else tool


async def _exposed_names(mounted: Mapping[str, FastMCP]):
    """Every exposed tool name, once per sub-server that exposes it."""
    return [_exposed(namespace, tool.name) for namespace, sub in mounted.items() for tool in await sub.list_tools()]


async def _check_unique(mounted: Mapping[str, FastMCP]):
    """FastMCP only warns when two mounts expose one name; we refuse to start."""
    names = Counter(await _exposed_names(mounted))
    if clashes := sorted(name for name, count in names.items() if count > 1):
        raise ValueError(f"duplicate tool names across sub-servers: {', '.join(clashes)}")


def build_server(deps: Deps, *, domains: Mapping[str, SubServerFactory] = DOMAINS):
    own = {namespace: build(deps) for namespace, build in domains.items()}

    async def own_names():
        return set(await _exposed_names(own))

    # HA last and unprefixed: its tools keep their own names, and own tools win a clash (ha.py).
    mounted = own | {"": ha.build(deps, own_names)}

    @asynccontextmanager
    async def refuse_collisions(_server: FastMCP):
        await _check_unique(own)
        yield {}

    server = FastMCP(
        "homelab",
        auth=_auth(deps.settings),
        middleware=[
            CallLog(),
            DomainErrors(),
            ResponseCap(max_size=deps.settings.max_response_bytes),
        ],  # outermost first
        lifespan=refuse_collisions,
        mask_error_details=True,
        on_duplicate="error",
    )
    add_health_route(server)
    for namespace, sub in mounted.items():
        server.mount(sub, namespace=namespace or None)
    return server
