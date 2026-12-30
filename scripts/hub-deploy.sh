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
