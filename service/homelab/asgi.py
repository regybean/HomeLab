from homelab.server import build_server
from homelab.settings import Settings


def create_app(settings: Settings):
    return build_server(settings).http_app(path="/mcp", stateless_http=True)
