from fastmcp import FastMCP
from fastmcp.server.auth.providers.jwt import StaticTokenVerifier

from homelab.settings import Settings
from homelab.system import system


def build_server(settings: Settings):
    auth = StaticTokenVerifier(
        tokens={
            settings.app_token.get_secret_value(): {"client_id": "app", "scopes": []},
            settings.cc_token.get_secret_value(): {"client_id": "cc", "scopes": []},
        }
    )
    server = FastMCP("homelab", auth=auth, mask_error_details=True, on_duplicate="error")
    server.mount(system, namespace="system")
    return server
