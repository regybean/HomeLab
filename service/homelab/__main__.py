import sys

import uvicorn
from pydantic import ValidationError

from homelab.asgi import create_app
from homelab.deps import Deps
from homelab.settings import Settings


def load_settings():
    try:
        return Settings()  # pyright: ignore[reportCallIssue]  # fields come from env
    except ValidationError as exc:
        prefix = Settings.model_config.get("env_prefix", "")
        names = sorted(f"{prefix}{err['loc'][0]}".upper() for err in exc.errors())
        sys.exit(f"homelab: missing or invalid required env var(s): {', '.join(names)}")


def main():
    uvicorn.run(create_app(Deps.from_settings(load_settings())), host="0.0.0.0", port=8000)


if __name__ == "__main__":
    main()
