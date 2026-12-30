#!/usr/bin/env bash
# Usage: scripts/smoke.sh  (via `just smoke`)
# Brings up Mosquitto + the Service (built from this checkout, HA left out) and checks the
# Gateway over HTTP. Uses `docker compose` when Docker is present, else `podman compose`;
# override with COMPOSE="podman compose".
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

if [[ -z "${COMPOSE:-}" ]]; then
  if command -v docker >/dev/null && docker compose version >/dev/null 2>&1; then
    COMPOSE="docker compose"
  else
    COMPOSE="podman compose"
  fi
fi
read -ra COMPOSE_CMD <<<"$COMPOSE"

URL="http://127.0.0.1:8000"
GATEWAY_APP_TOKEN="$(openssl rand -hex 32)"
GATEWAY_CC_TOKEN="$(openssl rand -hex 32)"
GATEWAY_HA_TOKEN="$(openssl rand -hex 32)" # HA is absent here; scripts/smoke-ha.sh uses a real one
export GATEWAY_APP_TOKEN GATEWAY_CC_TOKEN GATEWAY_HA_TOKEN

compose() {
  "${COMPOSE_CMD[@]}" -p homelab-smoke -f compose.yaml -f compose.smoke.yaml "$@"
}

pass() { echo "ok   $*"; }
fail() {
  echo "FAIL $*" >&2
  exit 1
}

cleanup() {
  local status=$?
  if ((status != 0)); then
    compose logs --no-color service mosquitto >&2 || true
  fi
  compose down --volumes --remove-orphans >/dev/null 2>&1 || true
  exit "$status"
}
trap cleanup EXIT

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
