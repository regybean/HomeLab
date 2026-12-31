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

# Router picked another IP: rerun with HUB_IP moves the alias, keeps one block and other hosts.
printf 'Host later\n  HostName 10.0.0.2\n' >>"$config"
HOME="$home" HUB_IP=192.168.1.20 "$REPO_ROOT/scripts/mac-ssh-alias.sh" >/dev/null
HOME="$home" HUB_IP=192.168.1.20 "$REPO_ROOT/scripts/mac-ssh-alias.sh" | grep -q '^ok' || { echo "FAIL: second move not a no-op"; exit 1; }
[[ "$(grep -c '^Host hub$' "$config")" -eq 1 ]] || { echo "FAIL: hub alias count != 1 after move"; cat "$config"; exit 1; }
[[ "$(ssh -G -F "$config" hub 2>/dev/null | awk '$1 == "hostname" {print $2}')" == 192.168.1.20 ]] || { echo "FAIL: hub hostname not moved"; cat "$config"; exit 1; }
[[ "$(ssh -G -F "$config" other 2>/dev/null | awk '$1 == "hostname" {print $2}')" == 10.0.0.1 ]] || { echo "FAIL: other host changed"; exit 1; }
[[ "$(ssh -G -F "$config" later 2>/dev/null | awk '$1 == "hostname" {print $2}')" == 10.0.0.2 ]] || { echo "FAIL: later host changed"; exit 1; }
echo "PASS: ssh alias moves to a new HUB_IP"

# `Host hub` without HostName (hand-written block): the alias gains one, not a false "changed".
printf 'Host hub\n  User someone\n\nHost other\n  HostName 10.0.0.1\n' >"$config"
HOME="$home" "$REPO_ROOT/scripts/mac-ssh-alias.sh" >/dev/null
HOME="$home" "$REPO_ROOT/scripts/mac-ssh-alias.sh" | grep -q '^ok' || { echo "FAIL: rerun after HostName add not a no-op"; cat "$config"; exit 1; }
[[ "$(ssh -G -F "$config" hub 2>/dev/null | awk '$1 == "hostname" {print $2}')" == 192.168.1.10 ]] || { echo "FAIL: HostName not added to hub block"; cat "$config"; exit 1; }
[[ "$(ssh -G -F "$config" hub 2>/dev/null | awk '$1 == "user" {print $2}')" == someone ]] || { echo "FAIL: hub user changed"; exit 1; }
[[ "$(ssh -G -F "$config" other 2>/dev/null | awk '$1 == "hostname" {print $2}')" == 10.0.0.1 ]] || { echo "FAIL: other host changed"; exit 1; }
echo "PASS: HostName added to a hub block that lacks one"
