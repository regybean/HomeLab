#!/usr/bin/env bash
# Mac side: adds an `ssh hub` alias to ~/.ssh/config if missing, or points it at
# HUB_IP when the router reservation picked another address.
set -euo pipefail

HUB_IP="${HUB_IP:-192.168.1.10}"
HUB_USER="${HUB_USER:-regan}"
config="$HOME/.ssh/config"

mkdir -p "$HOME/.ssh"
chmod 700 "$HOME/.ssh"
touch "$config"
chmod 600 "$config"

if grep -q '^Host hub$' "$config"; then
  # HostName inside the `Host hub` block only.
  current="$(awk '/^Host /{inblock = ($0 == "Host hub")} inblock && $1 == "HostName" {print $2}' "$config")"
  if [[ "$current" == "$HUB_IP" ]]; then
    echo "ok       ssh-alias (Host hub -> $HUB_IP already in $config)"
    exit 0
  fi
  tmp="$(mktemp)"
  if [[ -n "$current" ]]; then
    awk -v ip="$HUB_IP" '/^Host /{inblock = ($0 == "Host hub")} inblock && $1 == "HostName" {sub($2, ip)} {print}' "$config" >"$tmp"
  else
    awk -v ip="$HUB_IP" '{print} $0 == "Host hub" {print "  HostName " ip}' "$config" >"$tmp"
  fi
  cat "$tmp" >"$config"
  rm -f "$tmp"
  echo "changed  ssh-alias (Host hub -> $HUB_IP in $config, was ${current:-unset})"
  exit 0
fi

if [[ -s "$config" && -n "$(tail -c 1 "$config")" ]]; then
  echo >>"$config"
fi
cat >>"$config" <<EOF

Host hub
  HostName $HUB_IP
  User $HUB_USER
EOF
echo "changed  ssh-alias (added Host hub -> $HUB_USER@$HUB_IP to $config)"
