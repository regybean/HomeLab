from homelab.deps import Deps
from homelab.server import build_server


def create_app(deps: Deps):
    return build_server(deps).http_app(path="/mcp", stateless_http=True)
