"""Every tool's schema, as clients see it, matches a committed golden in tests/golden/tools/."""

import os
from pathlib import Path

from fastmcp import Client

from homelab.server import build_server
from tests.golden import assert_matches_golden, write_golden
from tests.support import make_deps

GOLDENS = Path(__file__).with_name("golden") / "tools"
REGENERATE = "just regen-goldens"


async def live_tools():
    async with Client(build_server(make_deps())) as client:
        tools = await client.list_tools()
    return {tool.name: tool.model_dump(mode="json", by_alias=True, exclude_none=True) for tool in tools}


async def test_every_tool_matches_its_golden():
    live = await live_tools()
    if os.environ.get("REGENERATE_GOLDENS") == "1":
        for stale in GOLDENS.glob("*.json"):
            stale.unlink()
        for name, schema in live.items():
            write_golden(GOLDENS / f"{name}.json", schema)

    stale = sorted(path.stem for path in GOLDENS.glob("*.json") if path.stem not in live)
    assert not stale, f"goldens for tools that no longer exist: {stale}. Regenerate with `{REGENERATE}`."
    for name, schema in live.items():
        assert_matches_golden(GOLDENS / f"{name}.json", schema, REGENERATE)
