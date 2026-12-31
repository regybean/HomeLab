"""Headless HA setup, run inside the Service image so it works the same on the Hub and in the smoke.

    python -m homelab.ha_setup onboard [--password-stdin]  # else env HA_ADMIN_PASSWORD; prints a token
    python -m homelab.ha_setup sync-scripts   # env GATEWAY_HA_TOKEN; reload scripts.yaml, expose every script
    python -m homelab.ha_setup backup-config [--copies N]  # env GATEWAY_HA_TOKEN; local backups, keep N

`onboard` creates the admin user on a fresh HA (or logs in as it on a set-up one), finishes onboarding,
adds the MCP Server integration once, and prints a new long-lived token (Bitwarden key HA_TOKEN; the Service reads it as GATEWAY_HA_TOKEN).
`sync-scripts` is what makes a new HA script a Gateway tool: HA lists a script as its own MCP tool
only once it is exposed to Assist, and scripts are not exposed by default.
`backup-config` points HA's automatic backups at the local agent (ha/config/backups) and keeps the newest N;
the nightly automation in automations.yaml creates them, so HA's own schedule stays off.
"""

import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from contextlib import contextmanager
from datetime import UTC, datetime
from itertools import count

from websockets.sync.client import connect

DEFAULT_URL = "http://host.docker.internal:8123"


class HA:
    def __init__(self, url: str):
        self.url = url.rstrip("/")
        # HA's auth treats any URL as an IndieAuth client id; the base URL needs no registration.
        self.client_id = f"{self.url}/"

    def request(self, path: str, data: dict | None = None, *, token: str | None = None, form: bool = False):
        headers = {"Authorization": f"Bearer {token}"} if token else {}
        body = None
        if data is not None:
            body = (urllib.parse.urlencode(data) if form else json.dumps(data)).encode()
            headers["Content-Type"] = "application/x-www-form-urlencoded" if form else "application/json"
        req = urllib.request.Request(f"{self.url}{path}", body, headers)
        with urllib.request.urlopen(req, timeout=30) as resp:
            raw = resp.read()
        return json.loads(raw or b"null")

    def wait_until_up(self, seconds: float):
        deadline = time.monotonic() + seconds
        while True:
            try:
                return self.request("/api/onboarding")
            except (urllib.error.URLError, ConnectionError, TimeoutError):
                if time.monotonic() > deadline:
                    raise
                time.sleep(2)

    def access_token(self, code: str):
        grant = {"grant_type": "authorization_code", "code": code, "client_id": self.client_id}
        return self.request("/auth/token", grant, form=True)["access_token"]

    def create_admin(self, username: str, password: str):
        user = {
            "client_id": self.client_id,
            "name": "Admin",
            "username": username,
            "password": password,
            "language": "en",
        }
        return self.access_token(self.request("/api/onboarding/users", user)["auth_code"])

    def login(self, username: str, password: str):
        start = {"client_id": self.client_id, "handler": ["homeassistant", None], "redirect_uri": self.client_id}
        flow = self.request("/auth/login_flow", start)
        done = self.request(
            f"/auth/login_flow/{flow['flow_id']}",
            {"client_id": self.client_id, "username": username, "password": password},
        )
        if done.get("type") != "create_entry":
            raise SystemExit(f"ha_setup: login as {username} failed: {done.get('errors')}")
        return self.access_token(done["result"])

    def finish_onboarding(self, token: str, steps: list[dict]):
        pending = {step["step"] for step in steps if not step["done"]}
        bodies = {
            "core_config": {},
            "analytics": {},
            "integration": {"client_id": self.client_id, "redirect_uri": self.client_id},
        }
        for step, body in bodies.items():
            if step in pending:
                self.request(f"/api/onboarding/{step}", body, token=token)

    def ensure_mcp_server(self, token: str):
        entries = self.request("/api/config/config_entries/entry", token=token)
        if any(entry["domain"] == "mcp_server" for entry in entries):
            return
        flow = self.request("/api/config/config_entries/flow", {"handler": "mcp_server"}, token=token)
        # 2026.12's flow has an empty form and creates "All LLM APIs" on submit.
        while flow["type"] == "form":
            flow = self.request(f"/api/config/config_entries/flow/{flow['flow_id']}", {}, token=token)
        if flow["type"] != "create_entry":
            raise SystemExit(f"ha_setup: MCP Server setup ended with {flow['type']}: {flow}")

    @contextmanager
    def websocket(self, token: str):
        """HA's websocket API: auth handshake, then numbered commands."""
        with connect(self.url.replace("http", "ws", 1) + "/api/websocket") as ws:
            ws.recv()  # auth_required
            ws.send(json.dumps({"type": "auth", "access_token": token}))
            if json.loads(ws.recv())["type"] != "auth_ok":
                raise SystemExit("ha_setup: websocket auth failed")
            ids = count(1)

            def call(command: dict):
                msg_id = next(ids)
                ws.send(json.dumps({"id": msg_id, **command}))
                while (reply := json.loads(ws.recv())).get("id") != msg_id:
                    pass
                if not reply["success"]:
                    raise SystemExit(f"ha_setup: {command['type']} failed: {reply['error']}")
                return reply["result"]

            yield call


def onboard(ha: HA, username: str, password: str):
    steps = ha.wait_until_up(seconds=300)
    user_done = next(step["done"] for step in steps if step["step"] == "user")
    token = ha.login(username, password) if user_done else ha.create_admin(username, password)
    ha.finish_onboarding(token, steps)
    ha.ensure_mcp_server(token)
    # HA refuses a second token with the same client name, so a rerun (rotation) gets a fresh one.
    name = f"gateway {datetime.now(UTC).isoformat()}"
    with ha.websocket(token) as call:
        return call({"type": "auth/long_lived_access_token", "client_name": name, "lifespan": 3650})


def sync_scripts(ha: HA, token: str):
    ha.wait_until_up(seconds=300)
    ha.request("/api/services/script/reload", {}, token=token)
    with ha.websocket(token) as call:
        scripts = [
            state["entity_id"] for state in call({"type": "get_states"}) if state["entity_id"].startswith("script.")
        ]
        if scripts:
            expose = {"assistants": ["conversation"], "entity_ids": scripts, "should_expose": True}
            call({"type": "homeassistant/expose_entity", **expose})
    return scripts


def backup_config(ha: HA, token: str, copies: int):
    ha.wait_until_up(seconds=300)
    with ha.websocket(token) as call:
        call(
            {
                "type": "backup/config/update",
                "automatic_backups_configured": True,
                "create_backup": {"agent_ids": ["backup.local"], "include_database": True},
                "retention": {"copies": copies, "days": None},
                "schedule": {"recurrence": "never"},
            }
        )
        return call({"type": "backup/config/info"})["config"]


def _env(name: str):
    if not (value := os.environ.get(name)):
        sys.exit(f"ha_setup: set {name}")
    return value


def main(argv: list[str] | None = None):
    parser = argparse.ArgumentParser(prog="python -m homelab.ha_setup")
    parser.add_argument("--url", default=os.environ.get("GATEWAY_HA_URL", DEFAULT_URL))
    commands = parser.add_subparsers(dest="command", required=True)
    onboard_cmd = commands.add_parser("onboard")
    onboard_cmd.add_argument("--username", default="admin")
    onboard_cmd.add_argument("--password-stdin", action="store_true", help="read the admin password from stdin")
    commands.add_parser("sync-scripts")
    backup_cmd = commands.add_parser("backup-config")
    backup_cmd.add_argument("--copies", type=int, default=7, help="local automatic backups to keep")
    args = parser.parse_args(argv)

    ha = HA(args.url)
    if args.command == "onboard":
        password = sys.stdin.read().strip() if args.password_stdin else _env("HA_ADMIN_PASSWORD")
        print(onboard(ha, args.username, password))
    elif args.command == "backup-config":
        config = backup_config(ha, _env("GATEWAY_HA_TOKEN"), args.copies)
        print(f"backups: agents {config['create_backup']['agent_ids']}, keep {config['retention']['copies']}")
    else:
        for entity_id in sync_scripts(ha, _env("GATEWAY_HA_TOKEN")):
            print(f"exposed {entity_id}", file=sys.stderr)


if __name__ == "__main__":
    main()
