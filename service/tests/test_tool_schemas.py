"""Each tool's schema, as clients see it, is committed in tests/tool_schemas/<tool>.json.

A failure here means a tool's contract changed. If you meant it, run `just update-tool-schemas`
(sets UPDATE_TOOL_SCHEMAS=1, rewrites the files) and review the git diff before committing.
"""

import json
import os
from pathlib import Path

from fastmcp import Client

from homelab.server import build_server
from tests.support import make_deps

SCHEMAS = Path(__file__).with_name("tool_schemas")


async def live_schemas():
    """Tool name -> schema as pretty JSON, so a failure shows a line diff."""
    async with Client(build_server(make_deps())) as client:
        tools = await client.list_tools()
    return {
        tool.name: json.dumps(tool.model_dump(mode="json", by_alias=True, exclude_none=True), indent=2, sort_keys=True)
        + "\n"
        for tool in tools
    }


def committed_schemas():
    return {path.stem: path.read_text(encoding="utf-8") for path in SCHEMAS.glob("*.json")}


async def test_tool_schemas_match_the_committed_files():
    live = await live_schemas()
    if os.environ.get("UPDATE_TOOL_SCHEMAS") == "1":
        for path in SCHEMAS.glob("*.json"):
            path.unlink()
        for name, schema in live.items():
            (SCHEMAS / f"{name}.json").write_text(schema, encoding="utf-8")

    committed = committed_schemas()
    hint = "tool schema changed; if intended: just update-tool-schemas"
    assert sorted(live) == sorted(committed), hint
    for name, schema in live.items():
        assert schema == committed[name], hint
