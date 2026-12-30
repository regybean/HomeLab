from typing import Literal

from fastmcp import FastMCP
from pydantic import BaseModel
from starlette.requests import Request
from starlette.responses import JSONResponse


class Health(BaseModel):
    status: Literal["ok"] = "ok"


def add_health_route(server: FastMCP):
    """`/health` for the compose healthcheck. No auth: private because Funnel only serves `/mcp`."""

    @server.custom_route("/health", methods=["GET"], include_in_schema=False)
    async def health(_request: Request):
        return JSONResponse(Health().model_dump())
