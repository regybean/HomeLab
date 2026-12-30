from dataclasses import dataclass

from fastmcp import FastMCP
from fastmcp.client.transports import ClientTransport, StreamableHttpTransport

from homelab.settings import Settings

# Where HA's MCP server lives: streamable HTTP in production, an in-memory FastMCP in tests.
type Upstream = ClientTransport | FastMCP


@dataclass(frozen=True)
class Deps:
    """Everything the Service reaches outside itself. Tests hand in fakes; add adapters here as features land."""

    settings: Settings
    ha: Upstream

    @classmethod
    def from_settings(cls, settings: Settings):
        ha = StreamableHttpTransport(f"{settings.ha_url}/api/mcp", auth=settings.ha_token.get_secret_value())
        return cls(settings=settings, ha=ha)
