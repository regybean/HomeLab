from collections.abc import Sequence
from typing import Any

import pydantic_core
from fastmcp.exceptions import ToolError
from fastmcp.server.middleware import CallNext, MiddlewareContext
from fastmcp.server.middleware.response_limiting import ResponseLimitingMiddleware
from fastmcp.tools.base import Tool, ToolResult


class ResponseCap(ResponseLimitingMiddleware):
    """Refuses a reply over the cap. The stock middleware truncates to text and strips every output schema."""

    async def on_list_tools(self, context: MiddlewareContext[Any], call_next: CallNext[Any, Sequence[Tool]]):
        return await call_next(context)

    async def on_call_tool(self, context: MiddlewareContext[Any], call_next: CallNext[Any, Any]):
        result = await call_next(context)
        if not isinstance(result, ToolResult):
            return result
        size = len(pydantic_core.to_json(result, fallback=str))
        if size > self.max_size:
            raise ToolError(f"{context.message.name} replied {size} bytes, over the {self.max_size} byte cap")
        return result
