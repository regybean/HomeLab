#!/usr/bin/env bash
# Usage: scripts/smoke-ha.sh  (via `just smoke-ha`)
# Real HA in compose, onboarded headlessly (homelab.ha_setup), proxied by the Gateway. Checks:
# HA tools listed over HTTP with the cc token, a script added to scripts.yaml shows up after
# `ha_setup sync-scripts`, and own tools keep working while HA restarts.
# Not in CI: pulls the ~2.6GB HA image. Uses `docker compose` if present, else `podman compose`.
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
HA_TOKEN="placeholder-until-onboarded"
HA_ADMIN_PASSWORD="$(openssl rand -hex 16)"
mkdir -p "$HOME/.cache"
HA_CONFIG_DIR="$(mktemp -d "$HOME/.cache/homelab-smoke-ha.XXXXXX")"
export GATEWAY_APP_TOKEN GATEWAY_CC_TOKEN HA_TOKEN HA_ADMIN_PASSWORD HA_CONFIG_DIR
cp ha/config/*.yaml "$HA_CONFIG_DIR/"
cp -R ha/config/packages "$HA_CONFIG_DIR/"

compose() {
  "${COMPOSE_CMD[@]}" -p homelab-smoke-ha -f compose.yaml -f compose.smoke.yaml -f compose.smoke-ha.yaml "$@"
}

pass() { echo "ok   $*"; }
fail() {
  echo "FAIL $*" >&2
  exit 1
}

cleanup() {
  local status=$?
  HA_TOKEN="${HA_TOKEN:-unset}" # compose refuses to run, even `down`, without it
  if ((status != 0)); then
    compose logs --no-color --tail 100 service homeassistant >&2 || true
  fi
  compose down --volumes --remove-orphans >/dev/null 2>&1 || true
  rm -rf "$HA_CONFIG_DIR" 2>/dev/null || echo "note: could not remove $HA_CONFIG_DIR" >&2
  exit "$status"
}
trap cleanup EXIT

# POST one stateless JSON-RPC call to /mcp with the cc token; prints the body.
rpc() {
  curl -sS -H "Authorization: Bearer $GATEWAY_CC_TOKEN" \
    -H 'Accept: application/json, text/event-stream' \
    -H 'Content-Type: application/json' \
    -d "$1" "$URL/mcp"
}
list_tools() { rpc '{"jsonrpc":"2.0","id":1,"method":"tools/list"}'; }
call_tool() { rpc "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{\"name\":\"$1\",\"arguments\":{}}}"; }
ha_setup() { compose run --rm --no-deps -T "$@"; }

# 1. HA up and onboarded through its own APIs; the long-lived token goes to the Gateway.
compose build service
compose up --detach homeassistant
HA_TOKEN="$(ha_setup -e HA_ADMIN_PASSWORD service python -m homelab.ha_setup onboard)"
[[ -n "$HA_TOKEN" ]] || fail "onboard printed no token"
pass "HA onboarded, long-lived token created, MCP Server set up"

compose up --detach --build --wait service
tools="$(list_tools)"
[[ "$tools" == *'"name":"system_ping"'* ]] || fail "system_ping not listed: $tools"
[[ "$tools" == *'"name":"homeassistant__GetLiveContext"'* ]] || fail "HA tools not listed: $tools"
pass "own and HA tools listed over HTTP with the cc token"

# 2. A new HA script becomes a tool with no Gateway change.
[[ "$tools" != *script__smoke_hello* ]] || fail "smoke_hello listed before it exists"
cat >>"$HA_CONFIG_DIR/scripts.yaml" <<'YAML'
smoke_hello:
  alias: Smoke hello
  description: Added by the HA smoke test.
  sequence: []
YAML
sed -i.bak '/^{}$/d' "$HA_CONFIG_DIR/scripts.yaml" # tracked scripts.yaml may be an empty `{}`
ha_setup service python -m homelab.ha_setup sync-scripts
tools="$(list_tools)"
[[ "$tools" == *'"name":"script__smoke_hello"'* ]] || fail "new script not listed: $tools"
pass "new HA script listed after sync-scripts"

# Backup retention, as the go-live wizard sets it; idempotent.
for _ in 1 2; do
  out="$(ha_setup service python -m homelab.ha_setup backup-config --copies 7)"
done
[[ "$out" == "backups: agents ['backup.local'], keep 7" ]] || fail "backup-config: $out"
pass "HA keeps 7 local automatic backups"

# 3. HA down: own tools work, only proxied calls fail.
compose stop homeassistant
res="$(call_tool system_ping)"
[[ "$res" == *'"pong":true'* ]] || fail "system_ping while HA down: $res"
[[ "$(list_tools)" == *'"name":"system_ping"'* ]] || fail "system_ping not listed while HA down"
res="$(call_tool script__smoke_hello)"
[[ "$res" == *'"isError":true'* || "$res" == *'"error"'* ]] || fail "proxied call succeeded while HA down: $res"
pass "own tools work while HA is down; proxied calls fail"

compose start homeassistant
for _ in $(seq 60); do
  res="$(call_tool script__smoke_hello)"
  [[ "$res" == *'"isError":false'* ]] && break
  sleep 3
done
[[ "$res" == *'"isError":false'* ]] || fail "proxied call after HA restart: $res"
pass "proxied calls recover after HA restarts"

echo "smoke-ha passed"
