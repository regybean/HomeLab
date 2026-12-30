#!/usr/bin/env bash
# Checks scripts/mac-ssh-alias.sh appends the `hub` alias once and keeps existing config.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
home="$(mktemp -d)"
trap 'rm -rf "$home"' EXIT

mkdir -p "$home/.ssh"
printf 'Host other\n  HostName 10.0.0.1\n' >"$home/.ssh/config"

HOME="$home" "$REPO_ROOT/scripts/mac-ssh-alias.sh"
HOME="$home" "$REPO_ROOT/scripts/mac-ssh-alias.sh"

config="$home/.ssh/config"
[[ "$(grep -c '^Host hub$' "$config")" -eq 1 ]] || { echo "FAIL: hub alias count != 1"; cat "$config"; exit 1; }
grep -q '^Host other$' "$config" || { echo "FAIL: existing config lost"; exit 1; }
[[ "$(ssh -G -F "$config" hub 2>/dev/null | awk '$1 == "hostname" {print $2}')" == 192.168.1.10 ]] || { echo "FAIL: hub hostname"; exit 1; }
[[ "$(ssh -G -F "$config" hub 2>/dev/null | awk '$1 == "user" {print $2}')" == regan ]] || { echo "FAIL: hub user"; exit 1; }
[[ "$(stat -f '%Lp' "$config" 2>/dev/null || stat -c '%a' "$config")" == 600 ]] || { echo "FAIL: config mode"; exit 1; }
echo "PASS: ssh alias added once, existing config kept"
