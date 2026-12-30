#!/usr/bin/env bash
# Mac side: sets up the Hub over SSH. Re-runnable.
#   1. adds the `ssh hub` alias to ~/.ssh/config (if missing)
#   2. clones or fast-forwards the repo at /opt/homelab on the Hub
#   3. runs scripts/hub-setup.sh there as root; it prompts for the
#      secrets-manager token on the first run (read from stdin, never argv)
#
# Usage: scripts/hub-bootstrap.sh [--host regan@hub.local] [hub-setup.sh options]
# Before the router reservation exists use --host regan@hub.local; after, the default `hub`.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_URL="${HUB_REPO_URL:-https://github.com/regybean/HomeLab.git}"
REPO_REF="${HUB_REPO_REF:-main}"
host=hub

if [[ "${1:-}" == --host ]]; then
  host="$2"
  shift 2
fi

"$REPO_ROOT/scripts/mac-ssh-alias.sh"

setup_args=""
if [[ $# -gt 0 ]]; then
  setup_args="$(printf ' %q' "$@")"
fi

# One SSH session with a TTY so sudo can prompt once; the token prompt in
# hub-setup.sh reads from the same terminal.
ssh -t "$host" "sudo bash -euo pipefail -c '
  command -v git >/dev/null || { apt-get update -qq && apt-get install -y -qq git >/dev/null; }
  if [ ! -d /opt/homelab/.git ]; then git clone --quiet --branch $REPO_REF $REPO_URL /opt/homelab; fi
  git -C /opt/homelab fetch --quiet origin $REPO_REF
  git -C /opt/homelab checkout --quiet $REPO_REF
  git -C /opt/homelab merge --ff-only --quiet origin/$REPO_REF
  exec /opt/homelab/scripts/hub-setup.sh$setup_args
'"
