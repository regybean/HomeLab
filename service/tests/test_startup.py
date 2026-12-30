import os
import subprocess
import sys

import pytest


def start_with(**tokens: str):
    env = {k: v for k, v in os.environ.items() if not k.startswith("GATEWAY_")}
    env.update(tokens)
    return subprocess.run(
        [sys.executable, "-m", "homelab"],
        check=False,
        env=env,
        capture_output=True,
        text=True,
        timeout=30,
    )


def test_refuses_to_start_without_a_token():
    proc = start_with(GATEWAY_APP_TOKEN="app-secret")

    assert proc.returncode != 0
    assert "GATEWAY_CC_TOKEN" in proc.stderr


# compose passes an unset `${VAR}` through as an empty string
@pytest.mark.parametrize("empty", ["GATEWAY_APP_TOKEN", "GATEWAY_CC_TOKEN"])
def test_refuses_to_start_with_an_empty_token(empty: str):
    tokens = {"GATEWAY_APP_TOKEN": "app-secret", "GATEWAY_CC_TOKEN": "cc-secret", empty: ""}

    proc = start_with(**tokens)

    assert proc.returncode != 0
    assert empty in proc.stderr
