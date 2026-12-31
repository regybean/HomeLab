from typing import Any

import pydantic_core
from fastmcp.exceptions import ToolError
from fastmcp.server.middleware import CallNext, Middleware, MiddlewareContext
from fastmcp.tools.base import ToolResult


class ResponseCap(Middleware):
    """Refuses a reply over `max_size` bytes. FastMCP's ResponseLimitingMiddleware truncates to text
    and strips every output schema instead."""

    def __init__(self, *, max_size: int):
        self.max_size = max_size

    async def on_call_tool(self, context: MiddlewareContext[Any], call_next: CallNext[Any, Any]):
        result = await call_next(context)
        if not isinstance(result, ToolResult):
            return result
        size = len(pydantic_core.to_json(result, fallback=str))
        if size > self.max_size:
            raise ToolError(f"{context.message.name} replied {size} bytes, over the {self.max_size} byte cap")
        return result
