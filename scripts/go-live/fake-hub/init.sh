#!/usr/bin/env bash
# Fake Hub PID 1: sshd, plus a fake reboot (fake systemctl touches reboot-request):
# every SSH session drops, the boot time changes, sshd comes back.
set -euo pipefail

echo "regan:$HUB_PASSWORD" | chpasswd
install -d -m 700 -o regan -g regan /home/regan/.ssh
printf '%s\n' "$HUB_PUBKEY" >/home/regan/.ssh/authorized_keys
chown regan:regan /home/regan/.ssh/authorized_keys
chmod 600 /home/regan/.ssh/authorized_keys
date +%s >/fake/state/boot-time
# sudo drops the env, so fake bws reads the expected token from here.
printf %s "$FAKE_BWS_TOKEN" >/fake/state/bws-token-expected

while true; do
  /usr/sbin/sshd -D -e &
  sshd_pid=$!
  until [[ -f /fake/state/reboot-request ]]; do sleep 1; done
  rm -f /fake/state/reboot-request
  sleep 1
  kill "$sshd_pid" 2>/dev/null || true
  pkill sshd || true
  wait "$sshd_pid" 2>/dev/null || true
  sleep 3
  date +%s%N >/fake/state/boot-time
done
