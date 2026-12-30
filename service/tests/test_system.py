from fastmcp import Client
from pydantic import SecretStr

from homelab.server import build_server
from homelab.settings import Settings


def make_settings():
    return Settings(app_token=SecretStr("app-secret"), cc_token=SecretStr("cc-secret"))


async def test_ping_returns_pong():
    async with Client(build_server(make_settings())) as client:
        result = await client.call_tool("system_ping", {})

    assert result.structured_content == {"pong": True}
