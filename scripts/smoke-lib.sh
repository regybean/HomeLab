# shellcheck shell=bash
# Sourced by smoke.sh and smoke-ha.sh: compose command, fresh Gateway tokens, pass/fail,
# and an EXIT trap that dumps logs on failure and takes the stack down.
# `docker compose` when Docker is present, else `podman compose`; COMPOSE= overrides.

if [[ -z "${COMPOSE:-}" ]]; then
  if command -v docker >/dev/null && docker compose version >/dev/null 2>&1; then
    COMPOSE="docker compose"
  else
    COMPOSE="podman compose"
  fi
fi
read -ra SMOKE_COMPOSE <<<"$COMPOSE"
SMOKE_ARGS=()
SMOKE_LOGS=()

# shellcheck disable=SC2034 # used by the sourcing scripts
URL="http://127.0.0.1:8000"
GATEWAY_APP_TOKEN="$(openssl rand -hex 32)"
GATEWAY_CC_TOKEN="$(openssl rand -hex 32)"
export GATEWAY_APP_TOKEN GATEWAY_CC_TOKEN

pass() { echo "ok   $*"; }
fail() {
  echo "FAIL $*" >&2
  exit 1
}

# smoke_init PROJECT "SERVICES TO LOG ON FAILURE" COMPOSE_FILE...
smoke_init() {
  local file
  SMOKE_ARGS=(-p "$1")
  read -ra SMOKE_LOGS <<<"$2"
  shift 2
  for file in "$@"; do SMOKE_ARGS+=(-f "$file"); done
  trap _smoke_cleanup EXIT
}

compose() { "${SMOKE_COMPOSE[@]}" "${SMOKE_ARGS[@]}" "$@"; }

# Runs smoke_teardown too, if the caller defines one.
_smoke_cleanup() {
  local status=$?
  export HA_TOKEN="${HA_TOKEN:-unset}" # compose refuses to run, even `down`, without it
  if ((status != 0)); then
    compose logs --no-color --tail 100 "${SMOKE_LOGS[@]}" >&2 || true
  fi
  compose down --volumes --remove-orphans >/dev/null 2>&1 || true
  if declare -F smoke_teardown >/dev/null; then smoke_teardown; fi
  exit "$status"
}
