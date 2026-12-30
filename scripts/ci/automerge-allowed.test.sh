#!/usr/bin/env bash
# Dry run of the Dependabot automerge rule: HA image bumps wait for a manual merge.
set -euo pipefail

script="$(dirname "$0")/automerge-allowed.sh"
failures=0

expect() {
  local want="$1" names="$2" got=allowed
  "$script" "$names" >/dev/null || got=blocked
  if [[ "$got" != "$want" ]]; then
    echo "FAIL: '$names' -> $got, want $want"
    failures=$((failures + 1))
  fi
}

expect blocked "ghcr.io/home-assistant/home-assistant"
expect blocked "homeassistant/home-assistant"
expect blocked "eclipse-mosquitto, ghcr.io/home-assistant/home-assistant"
expect allowed "eclipse-mosquitto"
expect allowed "fastmcp"
expect allowed "actions/checkout, docker/build-push-action"
expect blocked ""

[[ $failures -eq 0 ]] && echo "automerge-allowed: ok"
exit "$failures"
