#!/usr/bin/env bash
# Usage: scripts/smoke.sh  (via `just smoke`)
# Brings up Mosquitto + the Service (built from this checkout, HA left out) and checks the
# Gateway over HTTP. Compose command and helpers: scripts/smoke-lib.sh.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

# shellcheck source=scripts/smoke-lib.sh
. scripts/smoke-lib.sh
HA_TOKEN="$(openssl rand -hex 32)" # HA is absent here; scripts/smoke-ha.sh uses a real one
export HA_TOKEN
smoke_init homelab-smoke "service mosquitto" compose.yaml compose.smoke.yaml

# POST one stateless JSON-RPC call to /mcp; prints the HTTP status then the body.
mcp() {
  local token="$1" body
  body='{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"system_ping","arguments":{}}}'
  local -a auth=()
  [[ -n "$token" ]] && auth=(-H "Authorization: Bearer $token")
  curl -sS -w '\n%{http_code}' ${auth[@]+"${auth[@]}"} \
    -H 'Accept: application/json, text/event-stream' \
    -H 'Content-Type: application/json' \
    -d "$body" "$URL/mcp"
}

status_of() { tail -n1 <<<"$1"; }

# 1. A missing required token stops the stack before anything starts.
if out="$(GATEWAY_CC_TOKEN='' compose config --quiet 2>&1)"; then
  fail "compose accepted an empty GATEWAY_CC_TOKEN"
fi
[[ "$out" == *GATEWAY_CC_TOKEN* ]] || fail "compose error does not name GATEWAY_CC_TOKEN: $out"
pass "compose refuses to start without GATEWAY_CC_TOKEN"

# 2. Up without HA: `service` pulls in only its depends_on (Mosquitto).
compose up --detach --build --wait service
running="$(compose ps --services --status running)"
[[ "$running" != *homeassistant* ]] || fail "HA is running; smoke expects it absent"
pass "service healthy with HA absent"

health="$(curl -sS "$URL/health")"
[[ "$health" == *'"status":"ok"'* ]] || fail "/health: $health"
pass "/health ok"

res="$(mcp "")"
[[ "$(status_of "$res")" == 401 ]] || fail "/mcp without token: $res"
pass "/mcp rejects a missing token"

res="$(mcp "not-the-token")"
[[ "$(status_of "$res")" == 401 ]] || fail "/mcp with invalid token: $res"
pass "/mcp rejects an invalid token"

res="$(mcp "$GATEWAY_APP_TOKEN")"
[[ "$(status_of "$res")" == 200 && "$res" == *'"pong":true'* ]] ||
  fail "system_ping with app token: $res"
pass "system_ping succeeds with the app token"

logs="$(compose logs --no-color --no-log-prefix service)"
grep '"tool": "system_ping"' <<<"$logs" | grep -q '"client_id": "app"' ||
  fail "no tool_call log line with client_id=app: $logs"
pass "log line carries client_id=app"

# 3. The Service itself refuses an empty token (compose passes `-e VAR=` through as "").
if out="$(compose run --rm --no-deps -T -e GATEWAY_CC_TOKEN= service 2>&1)"; then
  fail "service started with an empty GATEWAY_CC_TOKEN"
fi
[[ "$out" == *GATEWAY_CC_TOKEN* ]] || fail "service error does not name GATEWAY_CC_TOKEN: $out"
pass "service refuses to start without GATEWAY_CC_TOKEN"

echo "smoke passed"
