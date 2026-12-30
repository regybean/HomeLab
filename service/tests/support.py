"""Builders shared by the Service tests."""

from pydantic import SecretStr

from homelab.deps import Deps
from homelab.settings import Settings

APP_TOKEN = "app-secret"
CC_TOKEN = "cc-secret"


def make_deps(**settings):
    return Deps(settings=Settings(app_token=SecretStr(APP_TOKEN), cc_token=SecretStr(CC_TOKEN), **settings))
