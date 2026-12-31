#!/usr/bin/env bash
# The go-live wizard against podman stand-ins: a fake Hub container reached over
# SSH (sshd, sudo, real hub-bootstrap/hub-setup/hub-deploy scripts; fake apt,
# systemd, Docker, Tailscale, NetworkManager), fake bws (scripts/secrets/fake),
# fake gh/browser/ISO builder (fake-mac/). No real account or device is touched.
#
#   scripts/go-live.sh --dry-run           interactive: you answer the prompts
#   scripts/go-live/dry-run.sh --check     scripted answers, then assertions (just go-live-dry-run)
#
# GO_LIVE_DRY_KEEP=1 keeps the container and temp dir for poking around.
# pass/fail only echo, so `cond && pass || fail` is safe here.
# shellcheck disable=SC2015
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../.." && pwd)"
image=localhost/homelab-go-live-fake-hub
mode="${1:-interactive}"
real_home="$HOME"
# podman finds its machine via $HOME, which the wizard gets a fake of.
pm() { HOME="$real_home" podman "$@"; }

mkdir -p "$HOME/.cache"
# Under $HOME: the podman VM can't see /tmp, and the fake Hub mounts this dir.
dry="$(mktemp -d "$HOME/.cache/homelab-go-live-dry.XXXXXX")"
cid=""
# shellcheck disable=SC2329 # run by the EXIT trap
cleanup() {
  if [[ -n "${GO_LIVE_DRY_KEEP:-}" ]]; then
    echo "kept: $dry, container ${cid:0:12}"
    return
  fi
  [[ -z "$cid" ]] || pm rm -f "$cid" >/dev/null 2>&1 || true
  rm -rf "$dry"
}
trap cleanup EXIT

rand() { openssl rand -hex 12; }
hub_password="dry-hub-$(rand)"
FAKE_BWS_TOKEN="dry-bws-$(rand)"
project_id="$(uuidgen | tr '[:upper:]' '[:lower:]')"
wifi_psk="dry-wifi-$(rand)"
ghcr_token="ghp_dry$(rand)"

echo "building fake Hub image" >&2
pm build -q -t "$image" "$here/fake-hub" >/dev/null
ssh-keygen -q -t ed25519 -N '' -C go-live-dry-run -f "$dry/id_ed25519"
cid="$(pm run -d --hostname hub -p 127.0.0.1::22 -p 127.0.0.1::8123 -p 127.0.0.1::8000 \
  -e HUB_PASSWORD="$hub_password" -e HUB_PUBKEY="$(cat "$dry/id_ed25519.pub")" -e FAKE_BWS_TOKEN="$FAKE_BWS_TOKEN" \
  -v "$dry:/fake/mac" "$image")"
port_of() { pm port "$cid" "$1/tcp" | head -n 1 | sed 's/.*://'; }
ssh_port="$(port_of 22)"

# The Hub clones the repo from here: the working tree as one commit on main.
COPYFILE_DISABLE=1 tar --no-xattrs --no-mac-metadata -C "$root" --exclude .git --exclude .claude \
  --exclude .venv --exclude .go-live --exclude installer/build -cf - . |
  pm exec -i "$cid" sh -c 'mkdir -p /srv/homelab && tar -xf - -C /srv/homelab'
pm exec "$cid" sh -c 'cd /srv/homelab && git init -q -b main && git add -A &&
  git -c user.email=dry@run -c user.name=dry-run commit -qm "dry run"'

cat >"$dry/ssh_config" <<CFG
Host *
  HostName 127.0.0.1
  Port $ssh_port
  User regan
  IdentityFile $dry/id_ed25519
  IdentitiesOnly yes
  UserKnownHostsFile $dry/known_hosts
  StrictHostKeyChecking accept-new
  LogLevel ERROR
CFG
mkdir -p "$dry/home/.ssh"

export HOME="$dry/home"
export PATH="$here/fake-mac:$root/scripts/secrets/fake:$PATH"
export GO_LIVE_DRY_DIR="$dry" GO_LIVE_STATE_DIR="$dry/state" GO_LIVE_ENV_LOCAL="$dry/env.local"
export GO_LIVE_BUILD_ISO="$here/fake-mac/build-iso" GO_LIVE_ISO="$dry/hub-autoinstall.iso"
export GO_LIVE_HA_HELPER="$root/scripts/secrets/fake/ha-helper"
GO_LIVE_HA_URL="http://127.0.0.1:$(port_of 8123)"
GO_LIVE_FUNNEL_URL="http://127.0.0.1:$(port_of 8000)/mcp"
export GO_LIVE_HA_URL GO_LIVE_FUNNEL_URL
export GO_LIVE_ROUTER_SETTLE=1
export HUB_REPO_URL=/srv/homelab HUB_REPO_REF=main HUB_SSH_PUBKEY_FILE="$dry/id_ed25519.pub"
export SECRETS_RUNNER="$root/scripts/secrets/fake/runner" FAKE_BWS_TOKEN
export FAKE_BWS_DB="$dry/bws-db.json" FAKE_BWS_ARGV="$dry/bws-argv" FAKE_RUNNER_ARGV="$dry/runner-argv"
export FAKE_HA_PASSWORDS="$dry/ha-passwords"

wizard() { "$root/scripts/go-live.sh"; }

if [[ "$mode" != --check ]]; then
  cat <<MSG
Dry run. Type anything for Wi-Fi and passwords; Bitwarden needs these fakes:
  project ID:    $project_id
  access token:  $FAKE_BWS_TOKEN
  GitHub token:  anything starting ghp_
  DHCP pool:     192.168.1.64 to 192.168.1.253
MSG
  wizard
  exit
fi

# ── --check ──────────────────────────────────────────────────────────────
failures=0
fail() {
  echo "FAIL: $*"
  failures=$((failures + 1))
}
pass() { echo "ok   $*"; }

# One answer per human prompt, in order. The wizard's stdin shares this file's
# offset with fd 3, so whatever is left afterwards shows extra or missing prompts.
answers_a="$dry/answers-a"
answers_b="$dry/answers-b"
printf '%s\n' "DryNet" "$wifi_psk" "$wifi_psk" "$hub_password" "$hub_password" \
  "" "" "" "$project_id" "$FAKE_BWS_TOKEN" "not-a-classic-token" "END-A" >"$answers_a"
printf '%s\n' "$ghcr_token" \
  "" 192.168.1.64 192.168.1.253 "" y \
  "" n \
  "" "" "END-B" >"$answers_b"

echo "--- run A: stages 1-5, then a bad GitHub token (log $dry/run-a.log)"
exec 3<"$answers_a"
if wizard <&3 >"$dry/run-a.log" 2>&1; then fail "run A should stop at the bad token"; else pass "run A stops at stage 6"; fi
[[ "$(cat <&3)" == END-A ]] && pass "run A asked exactly the stage 1-6 prompts" || fail "run A prompt count off"
exec 3<&-
grep -q '^DONE_bitwarden=yes' "$dry/state/state.env" && ! grep -q '^DONE_ghcr=' "$dry/state/state.env" &&
  pass "stages 1-5 done, 6 not" || fail "state after run A: $(grep DONE_ "$dry/state/state.env" | xargs)"

echo "--- run B: resumes at stage 6 (log $dry/run-b.log)"
exec 3<"$answers_b"
if wizard <&3 >"$dry/run-b.log" 2>&1; then
  pass "run B finishes"
else
  fail "run B exited non-zero"
  tail -n 25 "$dry/run-b.log"
  exit 1
fi
[[ "$(cat <&3)" == END-B ]] && pass "run B asked exactly the stage 6-12 prompts" || fail "run B prompt count off"
exec 3<&-
[[ "$(grep -c '=yes$' <(grep '^DONE_' "$dry/state/state.env"))" == 12 ]] && pass "all 12 stages done" || fail "not all stages done"
grep -q '✓ 1/12 .*: done' "$dry/run-b.log" && pass "run B skipped finished stages" || fail "run B redid stage 1"

echo "--- run C: everything done, so a no-op"
cp "$dry/gh.log" "$dry/gh.before"
cp "$dry/state/state.env" "$dry/state.before"
compose_before="$(pm exec "$cid" cat /fake/state/docker/compose.log)"
if wizard </dev/null >"$dry/run-c.log" 2>&1; then pass "run C finishes"; else fail "run C exited non-zero"; fi
[[ "$(grep -c ': done' "$dry/run-c.log")" == 12 ]] && pass "run C reports 12 stages done" || fail "run C ran a stage"
cmp -s "$dry/gh.log" "$dry/gh.before" && cmp -s "$dry/state/state.env" "$dry/state.before" &&
  [[ "$(pm exec "$cid" cat /fake/state/docker/compose.log)" == "$compose_before" ]] &&
  pass "run C changed nothing" || fail "run C changed state, gh or the Hub"

echo "--- outcomes"
grep -q 'gh issue create --repo regybean/HomeLab .*--label type:spec --label needs-triage' "$dry/gh.log" &&
  pass "voice failed, so the fallback spec issue was opened" || fail "no fallback issue"
grep -q 'gh issue comment 1 --repo regybean/HomeLab' "$dry/gh.log" && grep -q 'issues/999' "$dry/gh.log" &&
  pass "summary commented on #1 and mentions the fallback issue" || fail "summary comment missing"
grep -q 'login.tailscale.com/a/' "$dry/open.log" && grep -q 'login.tailscale.com/f/funnel' "$dry/open.log" &&
  pass "Tailscale login and Funnel links opened" || fail "Tailscale links not opened"
[[ "$(pm exec "$cid" cat /etc/homelab/bws-token)" == "$FAKE_BWS_TOKEN" ]] &&
  pass "Hub token file holds the pasted token" || fail "Hub token file wrong"
pm exec "$cid" test -f /root/.docker/config.json && pass "Hub logged in to GHCR" || fail "no GHCR login"
pm exec "$cid" grep -q 'run .*backup-config --copies 7' /fake/state/docker/compose.log &&
  pass "HA backup retention set" || fail "HA backup retention not set"
pm exec "$cid" grep -q '^up -d --no-deps homeassistant' /fake/state/docker/compose.log &&
  pass "HA started alone before the full deploy" || fail "HA not started alone first"
[[ "$(/usr/bin/ssh -G -F "$HOME/.ssh/config" hub 2>/dev/null | awk '$1 == "hostname" {print $2}')" == 192.168.1.10 ]] &&
  pass "ssh hub alias points at 192.168.1.10" || fail "ssh hub alias wrong"
cc="$(jq -r '.[] | select(.key == "GATEWAY_CC_TOKEN") | .value' "$FAKE_BWS_DB")"
grep -qx "GATEWAY_CC_TOKEN=$cc" "$dry/env.local" && [[ "$(stat -f '%Lp' "$dry/env.local")" == 600 ]] &&
  pass "cc token in .env.local (600) for Claude Code" || fail ".env.local missing the cc token"
[[ ! -e "$dry/state/secrets" ]] && pass "secrets removed from the state dir" || fail "state secrets left behind"

echo "--- a deploy tick with no new commit still exposes HA scripts (made in the HA UI)"
syncs() { pm exec "$cid" grep -c 'sync-scripts' /fake/state/docker/compose.log || true; }
syncs_before="$(syncs)"
pm exec "$cid" systemctl start homelab-deploy.service >"$dry/deploy-tick.log" 2>&1 || fail "deploy tick exited non-zero"
[[ "$(syncs)" -eq $((syncs_before + 1)) ]] && pass "deploy tick ran sync-scripts" || fail "deploy tick skipped sync-scripts"

echo "--- GHCR token rotated in the secrets manager: the next hub-setup logs in again"
ghcr_rotated="ghp_rot$(rand)"
jq --arg v "$ghcr_rotated" 'map(if .key == "GHCR_READ_TOKEN" then .value = $v else . end)' "$FAKE_BWS_DB" >"$dry/db.tmp"
# Same inode: the fake Hub sees this dir through a bind mount, where a rename can briefly vanish.
cat "$dry/db.tmp" >"$FAKE_BWS_DB"
hub_setup() { pm exec "$cid" /opt/homelab/scripts/hub-setup.sh --skip-hardware --skip-browser </dev/null; }
hub_setup >"$dry/rotate-1.log" 2>&1 || fail "hub-setup after rotation exited non-zero"
hub_setup >"$dry/rotate-2.log" 2>&1 || fail "hub-setup rerun exited non-zero"
[[ "$(pm exec "$cid" jq -r '.auths["ghcr.io"].auth' /root/.docker/config.json)" == "$(printf 'regybean:%s' "$ghcr_rotated" | base64)" ]] &&
  grep -Eq '^changed +ghcr-login' "$dry/rotate-1.log" && grep -Eq '^ok +ghcr-login' "$dry/rotate-2.log" &&
  pass "rotated GHCR token applied once" || fail "rotated GHCR token not applied (or relogin every run)"

echo "--- no secret echoed or logged"
pm logs "$cid" >"$dry/hub-container.log" 2>&1 || true
leaks=0
while IFS= read -r value; do
  [[ -n "$value" ]] || continue
  for log in run-a.log run-b.log run-c.log deploy-tick.log rotate-1.log rotate-2.log state/state.env state/summary.md gh.log open.log runner-argv hub-container.log; do
    if grep -qF -- "$value" "$dry/$log" 2>/dev/null; then
      fail "a secret appears in $log"
      leaks=$((leaks + 1))
    fi
  done
done < <(printf '%s\n' "$wifi_psk" "$hub_password" "$FAKE_BWS_TOKEN" "$ghcr_token" "$ghcr_rotated"; jq -r '.[].value' "$FAKE_BWS_DB")
((leaks > 0)) || pass "no secret value in wizard output, state, gh calls or host command lines"

echo "--- $failures failure(s)"
exit "$failures"
