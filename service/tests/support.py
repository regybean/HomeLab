"""Builders shared by the Service tests."""

from fastmcp import FastMCP
from pydantic import SecretStr

from homelab.deps import Deps
from homelab.settings import Settings

APP_TOKEN = "app-secret"
CC_TOKEN = "cc-secret"
HA_TOKEN = "ha-secret"


def make_deps(*, ha=None, **settings):
    """`ha` is the fake HA MCP upstream; default exposes no tools."""
    return Deps(
        settings=Settings(
            app_token=SecretStr(APP_TOKEN),
            cc_token=SecretStr(CC_TOKEN),
            ha_token=SecretStr(HA_TOKEN),
            **settings,
        ),
        ha=ha or FastMCP("fake-ha"),
    )
