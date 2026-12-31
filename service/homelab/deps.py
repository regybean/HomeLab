from dataclasses import dataclass

from fastmcp.client.transports import StreamableHttpTransport

from homelab.settings import Settings


@dataclass(frozen=True)
class Deps:
    """Everything the Service reaches outside itself. Add adapters here as features land."""

    settings: Settings
    ha: StreamableHttpTransport  # HA's MCP server

    @classmethod
    def from_settings(cls, settings: Settings):
        ha = StreamableHttpTransport(f"{settings.ha_url}/api/mcp", auth=settings.ha_token.get_secret_value())
        return cls(settings=settings, ha=ha)
