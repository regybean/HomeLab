from pydantic import BaseModel

from homelab.annotations import READ
from homelab.deps import Deps
from homelab.domain import domain


class Pong(BaseModel):
    pong: bool


async def ping() -> Pong:
    """Check the house is reachable. Returns pong."""
    return Pong(pong=True)


def build(_deps: Deps):
    server = domain("system")
    server.tool(ping, annotations=READ)
    return server
