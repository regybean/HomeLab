from pydantic import SecretStr
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """Service config from env. Tokens are required: no defaults, ever."""

    model_config = SettingsConfigDict(env_prefix="GATEWAY_")

    app_token: SecretStr
    cc_token: SecretStr
    max_response_bytes: int = 1_000_000
