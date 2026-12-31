#!/usr/bin/env bash
# Usage: automerge-allowed.sh "<dependency-names>"  (comma-separated, from dependabot/fetch-metadata)
# Exit 0: Dependabot PR may automerge on green. Exit 1: needs a manual merge.
# HA releases can break integrations, so any PR touching the HA image waits for a human.
set -euo pipefail

names="${1:-}"

if [[ -z "$names" ]]; then
  echo "blocked: no dependency names"
  exit 1
fi

if [[ "$names" == *home-assistant* ]]; then
  echo "blocked: HA image bump needs a manual merge"
  exit 1
fi

echo "allowed: $names"
