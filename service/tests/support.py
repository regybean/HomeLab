"""Builders shared by the Service tests."""

from pydantic import SecretStr

from homelab.deps import Deps
from homelab.settings import Settings

APP_TOKEN = "app-secret"
CC_TOKEN = "cc-secret"
HA_TOKEN = "ha-secret"
# Nothing listens here: HA is absent, as when it is down. HA itself is tested for real by `just smoke-ha`.
NO_HA = "http://127.0.0.1:9"


def make_deps(**settings):
    return Deps.from_settings(
        Settings(
            app_token=SecretStr(APP_TOKEN),
            cc_token=SecretStr(CC_TOKEN),
            ha_token=SecretStr(HA_TOKEN),
            ha_url=NO_HA,
            **settings,
        )
    )
