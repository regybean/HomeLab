"""Domain errors are messages for the caller; anything else stays masked."""

from typing import Any

from fastmcp.exceptions import ToolError
from fastmcp.server.middleware import CallNext, Middleware, MiddlewareContext


class DomainError(Exception):
    """Raise (a subclass of) this from a tool when the caller should read why it failed."""


def domain_error_in(error: BaseException | None):
    """The first DomainError down *error*'s `__cause__` chain; FastMCP wraps a tool's error in a masked ToolError."""
    while error is not None:
        if isinstance(error, DomainError):
            return error
        error = error.__cause__
    return None


class DomainErrors(Middleware):
    async def on_call_tool(self, context: MiddlewareContext[Any], call_next: CallNext[Any, Any]):
        try:
            return await call_next(context)
        except Exception as error:
            if (found := domain_error_in(error)) is None:
                raise
            raise ToolError(str(found)) from found
