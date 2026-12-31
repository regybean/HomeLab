#!/usr/bin/env bash
# Mac side: sets up the Hub over SSH. Re-runnable.
#   1. adds the `ssh hub` alias to ~/.ssh/config (if missing)
#   2. clones or fast-forwards the repo at /opt/homelab on the Hub
#   3. runs scripts/hub-setup.sh there as root; it prompts for the
#      secrets-manager token on the first run (read from stdin, never argv)
#
# Interactive (stdin a terminal): sudo and hub-setup.sh prompt on the terminal.
# Piped (the go-live wizard): line 1 of stdin is the sudo password, the rest
# goes to hub-setup.sh (the token, when it asks).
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

# The Hub script, then the whole of it %q-quoted once for the remote login shell
# (bash on the Hub): values are single words at both levels, never code.
url="$(printf %q "$REPO_URL")"
ref="$(printf %q "$REPO_REF")"
setup_args=""
if [[ $# -gt 0 ]]; then
  setup_args="$(printf ' %q' "$@")"
fi
script="
  command -v git >/dev/null || { apt-get update -qq </dev/null && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq git </dev/null >/dev/null; }
  if [ ! -d /opt/homelab/.git ]; then git clone --quiet --branch $ref $url /opt/homelab; fi
  git -C /opt/homelab fetch --quiet origin $ref
  git -C /opt/homelab checkout --quiet $ref
  git -C /opt/homelab merge --ff-only --quiet origin/$ref
  exec /opt/homelab/scripts/hub-setup.sh$setup_args
"

# One SSH session with a TTY so sudo can prompt once; the token prompt in
# hub-setup.sh reads from the same terminal. Piped: no TTY, sudo reads stdin
# (-k so a cached sudo login can't leave the password for hub-setup.sh).
ssh_tty=(-t)
sudo_cmd=sudo
if [[ ! -t 0 ]]; then
  ssh_tty=(-T)
  sudo_cmd="sudo -k -S -p ''"
fi

# shellcheck disable=SC2029 # built here on purpose
ssh "${ssh_tty[@]}" "$host" "$sudo_cmd bash -euo pipefail -c $(printf %q "$script")"
