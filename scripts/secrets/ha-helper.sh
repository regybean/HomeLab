#!/usr/bin/env bash
# Real HA helper for seed.sh (`--ha-helper scripts/secrets/ha-helper.sh`), run on the Mac:
# `ha-helper.sh <ha-url> <user>`, admin password on stdin, prints a new long-lived token.
# Onboards a fresh HA (or logs in), adds the MCP Server integration: service/homelab/ha_setup.py.
set -euo pipefail
[[ $# -eq 2 ]] || { echo "ha-helper: want <ha-url> <user>" >&2; exit 2; }
cd "$(dirname "${BASH_SOURCE[0]}")/../../service"
exec uv run --quiet python -m homelab.ha_setup --url "$1" onboard --username "$2" --password-stdin
