#!/usr/bin/env bash
# `python -m homelab.ha_setup ARGS` in a one-off Service container of the Hub's
# compose stack (repo root). Secrets come from the caller's env: run it under `bws run --`.
#   bws run -- scripts/ha-setup.sh sync-scripts
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
exec docker compose run --rm --no-deps -T service python -m homelab.ha_setup "$@"
