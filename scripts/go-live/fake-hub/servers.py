"""Fake Hub HTTP: `ha PORT` answers like HA on the LAN; `service PORT` is the Gateway behind Funnel
(only /mcp, bearer tokens from GATEWAY_APP_TOKEN/GATEWAY_CC_TOKEN, CallLog-style lines with a ts)."""

import json
import os
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

KIND, PORT = sys.argv[1], int(sys.argv[2])
LOG = "/fake/state/service.log"


class Handler(BaseHTTPRequestHandler):
    def send(self, code, body=None):
        raw = json.dumps(body).encode() if body is not None else b""
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def do_GET(self):
        if KIND == "ha" and self.path in ("/manifest.json", "/api/onboarding"):
            self.send(200, {"name": "Home Assistant"})
        else:
            self.send(404)

    def do_POST(self):
        if KIND != "service" or self.path != "/mcp":
            self.send(404)
            return
        tokens = {os.environ["GATEWAY_APP_TOKEN"]: "app", os.environ["GATEWAY_CC_TOKEN"]: "cc"}
        client = tokens.get(self.headers.get("Authorization", "").removeprefix("Bearer "))
        if not client:
            self.send(401, {"error": "invalid_token"})
            return
        req = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))) or b"{}")
        if req.get("method") == "tools/list":
            result = {"tools": [{"name": "system_ping"}, {"name": "HassTurnOn"}, {"name": "script__good_night"}]}
        elif req.get("method") == "tools/call" and req["params"]["name"] == "system_ping":
            result = {"content": [{"type": "text", "text": '{"pong":true}'}], "structuredContent": {"pong": True}}
            line = {"event": "tool_call", "tool": "system_ping", "client_id": client, "outcome": "ok"}
            with open(LOG, "a") as log:
                log.write(f"{int(time.time())}\t{json.dumps(line)}\n")
        else:
            self.send(400, {"error": "unsupported"})
            return
        self.send(200, {"jsonrpc": "2.0", "id": req.get("id"), "result": result})

    def log_message(self, format, *args):
        pass


ThreadingHTTPServer(("0.0.0.0", PORT), Handler).serve_forever()
