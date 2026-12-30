from fastmcp import FastMCP
from mcp.types import ToolAnnotations
from pydantic import BaseModel

system = FastMCP("system")


class Pong(BaseModel):
    pong: bool


@system.tool(annotations=ToolAnnotations(read_only_hint=True, idempotent_hint=True))
async def ping() -> Pong:
    """Check the house is reachable. Returns pong."""
    return Pong(pong=True)
