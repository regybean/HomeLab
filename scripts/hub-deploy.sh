#!/usr/bin/env bash
# Hub side, run by homelab-deploy.service: pull repo, then pull and start the
# compose stack with secrets injected by `bws run`.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

BWS_ACCESS_TOKEN="$(<"${CREDENTIALS_DIRECTORY:?run via homelab-deploy.service}/bws-token")"
export BWS_ACCESS_TOKEN

git pull --ff-only --quiet
bws run -- docker compose pull --quiet
bws run -- docker compose up -d --remove-orphans

# HA lists a script as a Gateway tool only once it is reloaded and exposed to Assist.
# Every tick, not only when ha/config changed: scripts made in the HA UI need it too, and
# a tick that failed above retries it. Idempotent: HA reloads only changed scripts.
bws run -- docker compose run --rm --no-deps -T service python -m homelab.ha_setup sync-scripts
