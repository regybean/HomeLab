#!/usr/bin/env bash
# Mac side: adds an `ssh hub` alias to ~/.ssh/config if missing.
set -euo pipefail

HUB_IP="${HUB_IP:-192.168.1.10}"
HUB_USER="${HUB_USER:-regan}"
config="$HOME/.ssh/config"

mkdir -p "$HOME/.ssh"
chmod 700 "$HOME/.ssh"
touch "$config"
chmod 600 "$config"

if grep -q '^Host hub$' "$config"; then
  echo "ok       ssh-alias (Host hub already in $config)"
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
