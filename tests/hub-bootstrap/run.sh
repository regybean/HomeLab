#!/usr/bin/env bash
# Runs scripts/hub-setup.sh twice in a fresh Ubuntu systemd container (podman)
# and checks the second run changes nothing. PODMAN overrides the command (CI: "sudo podman").
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
IMAGE=homelab-hub-bootstrap-test
FLAGS=(--skip-hardware --skip-browser --skip-secrets)
TOKEN="test-bws-token-$RANDOM$RANDOM-do-not-leak"
LOG_DIR="$(mktemp -d)"
failures=0
read -ra podman <<<"${PODMAN:-podman}"

fail() {
  echo "FAIL: $*"
  failures=$((failures + 1))
}

pass() {
  echo "PASS: $*"
}

"${podman[@]}" build -q -t "$IMAGE" "$REPO_ROOT/tests/hub-bootstrap" >/dev/null
cid="$("${podman[@]}" run -d --privileged --systemd=always "$IMAGE")"
trap '"${podman[@]}" rm -f "$cid" >/dev/null' EXIT

in_hub() {
  "${podman[@]}" exec -i "$cid" "$@"
}

until [[ "$(in_hub systemctl is-system-running --wait 2>/dev/null || true)" =~ running|degraded ]]; do
  sleep 1
done

in_hub mkdir -p /opt/homelab
COPYFILE_DISABLE=1 tar --no-xattrs --no-mac-metadata -C "$REPO_ROOT" --exclude .git --exclude .claude --exclude .venv -cf - . | in_hub tar -xf - -C /opt/homelab

echo "--- run 1 (log: $LOG_DIR/run1.log)"
if printf '%s' "$TOKEN" | in_hub /opt/homelab/scripts/hub-setup.sh "${FLAGS[@]}" >"$LOG_DIR/run1.log" 2>&1; then
  pass "run 1 succeeds"
else
  fail "run 1 exited non-zero"
  tail -n 30 "$LOG_DIR/run1.log"
fi

echo "--- run 2 (log: $LOG_DIR/run2.log)"
if in_hub /opt/homelab/scripts/hub-setup.sh "${FLAGS[@]}" </dev/null >"$LOG_DIR/run2.log" 2>&1; then
  pass "run 2 succeeds"
else
  fail "run 2 exited non-zero"
  tail -n 30 "$LOG_DIR/run2.log"
fi

if grep -q '^changed' "$LOG_DIR/run1.log"; then
  pass "run 1 reports changes"
else
  fail "run 1 reports no changes"
fi

if grep -q '^changed' "$LOG_DIR/run2.log"; then
  fail "run 2 changed something:"
  grep '^changed' "$LOG_DIR/run2.log"
else
  pass "run 2 changes nothing"
fi

for step in wifi lid tailscale-login funnel ghcr-login battery; do
  if grep -Eq "^skipped +$step" "$LOG_DIR/run2.log"; then
    pass "$step reported as skipped"
  else
    fail "$step not reported as skipped"
  fi
done

if [[ "$(in_hub stat -c '%a %U %G' /etc/homelab/bws-token)" == "600 root root" ]]; then
  pass "token file is 600 root:root"
else
  fail "token file perms: $(in_hub stat -c '%a %U %G' /etc/homelab/bws-token)"
fi

if [[ "$(in_hub cat /etc/homelab/bws-token)" == "$TOKEN" ]]; then
  pass "token file holds the token from stdin"
else
  fail "token file content differs from stdin"
fi

if grep -qF "$TOKEN" "$LOG_DIR/run1.log" "$LOG_DIR/run2.log" || in_hub journalctl --no-pager | grep -qF "$TOKEN"; then
  fail "token appears in logs"
else
  pass "token absent from script output and journal"
fi

if in_hub systemd-analyze verify /etc/systemd/system/homelab-deploy.service /etc/systemd/system/homelab-deploy.timer; then
  pass "deploy units pass systemd-analyze verify"
else
  fail "systemd-analyze verify"
fi

if [[ "$(in_hub systemctl is-enabled homelab-deploy.timer)" == enabled ]] && in_hub systemctl is-active -q homelab-deploy.timer; then
  pass "deploy timer enabled and active"
else
  fail "deploy timer not enabled/active"
fi

for check in "docker compose version" "docker info" "bws --version" "tailscale version"; do
  read -ra cmd <<<"$check"
  if in_hub "${cmd[@]}" >/dev/null 2>&1; then
    pass "$check"
  else
    fail "$check"
  fi
done

# timesyncd won't run in a container (ConditionVirtualization), so check it is enabled.
if [[ "$(in_hub systemctl is-enabled systemd-timesyncd)" == enabled ]]; then
  pass "time sync enabled"
else
  fail "time sync off"
fi

echo "--- $failures failure(s)"
[[ $failures -eq 0 ]]
