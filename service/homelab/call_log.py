import json
import sys
import time
from typing import Any

from fastmcp.server.dependencies import get_access_token
from fastmcp.server.middleware import CallNext, Middleware, MiddlewareContext


def _client_id():
    token = get_access_token()
    return token.client_id if token else None


class CallLog(Middleware):
    """One JSON line per tool call on stdout: tool, client_id, outcome, duration_ms."""

    async def on_call_tool(self, context: MiddlewareContext[Any], call_next: CallNext[Any, Any]):
        start = time.perf_counter()
        line: dict[str, Any] = {"event": "tool_call", "tool": context.message.name, "client_id": _client_id()}
        try:
            result = await call_next(context)
        except Exception as error:
            _write(line, start, outcome="failed", error=str(error))
            raise
        _write(line, start, outcome="ok")
        return result


def _write(line: dict[str, Any], start: float, **fields: str):
    line.update(fields, duration_ms=round((time.perf_counter() - start) * 1000, 2))
    print(json.dumps(line), file=sys.stdout, flush=True)
