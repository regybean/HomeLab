import os
import subprocess
import sys


def test_refuses_to_start_without_a_token():
    env = {k: v for k, v in os.environ.items() if not k.startswith("GATEWAY_")}
    env["GATEWAY_APP_TOKEN"] = "app-secret"

    proc = subprocess.run(
        [sys.executable, "-m", "homelab"],
        check=False,
        env=env,
        capture_output=True,
        text=True,
        timeout=30,
    )

    assert proc.returncode != 0
    assert "GATEWAY_CC_TOKEN" in proc.stderr
