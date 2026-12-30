from pydantic import Field, SecretStr
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """Service config from env. Tokens are required: no defaults, ever. Empty counts as missing."""

    model_config = SettingsConfigDict(env_prefix="GATEWAY_")

    app_token: SecretStr = Field(min_length=1)
    cc_token: SecretStr = Field(min_length=1)
    max_response_bytes: int = 1_000_000
