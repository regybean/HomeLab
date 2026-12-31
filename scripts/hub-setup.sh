#!/usr/bin/env bash
# Hub side bootstrap: turns a fresh Ubuntu install into the Hub. Idempotent:
# every step checks before it acts. Run as root from the repo checkout at
# /opt/homelab (scripts/hub-bootstrap.sh does this from the Mac over SSH).
#
# The Bitwarden Secrets Manager machine-account token is read from stdin on
# the first run (or when the token file is missing) and never put on a
# command line.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HUB_REPO_DIR=/opt/homelab
CONFIG_DIR=/etc/homelab
TOKEN_FILE="$CONFIG_DIR/bws-token"
DEPLOY_ENV="$CONFIG_DIR/deploy.env"
BWS_VERSION=2.1.0
GHCR_USER=regybean
BATTERY_STOP_PERCENT=80

service_port=8000
bws_server_url=""
skip_hardware=false
skip_browser=false
skip_secrets=false
skip_token=false

usage() {
  cat <<EOF
Usage: sudo $0 [options] [< token]

  --skip-hardware          skip Wi-Fi and lid steps (no real laptop)
  --skip-browser           skip tailscale login and Funnel (need a browser click)
  --skip-secrets           skip GHCR login (needs a real secrets-manager token)
  --skip-token             before the secrets manager exists: skip the token, GHCR login
                           and deploy timer (the go-live wizard reruns without it)
  --service-port PORT      local Service port Funnel proxies /mcp to (default $service_port)
  --bws-server-url URL     Bitwarden server, e.g. https://vault.bitwarden.eu (default: bws default)
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --skip-hardware) skip_hardware=true ;;
    --skip-browser) skip_browser=true ;;
    --skip-secrets) skip_secrets=true ;;
    --skip-token) skip_token=true ;;
    --service-port) service_port="$2"; shift ;;
    --bws-server-url) bws_server_url="$2"; shift ;;
    -h | --help) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
  shift
done

die() {
  echo "error: $*" >&2
  exit 1
}

changes=0
step_changed=false

begin() {
  step_changed=false
}

report() {
  local status="$1" step="$2"
  shift 2
  [[ "$status" == changed ]] && changes=$((changes + 1))
  printf '%-8s %-16s %s\n' "$status" "$step" "$*"
}

finish() {
  if [[ "$step_changed" == true ]]; then report changed "$@"; else report ok "$@"; fi
}

# write_file PATH MODE CONTENT: writes only if content or mode differ.
write_file() {
  local path="$1" mode="$2" content="$3"
  if [[ -f "$path" && "$(cat "$path")" == "$content" && "$(stat -c %a "$path")" == "$mode" ]]; then
    return 0
  fi
  install -D -m "$mode" /dev/stdin "$path" <<<"$content"
  step_changed=true
}

apt_install() {
  local pkg missing=()
  for pkg in "$@"; do
    dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null | grep -q 'install ok installed' || missing+=("$pkg")
  done
  [[ ${#missing[@]} -eq 0 ]] && return 0
  # stdin may still hold the secrets-manager token for step_token.
  apt-get update -qq </dev/null
  DEBIAN_FRONTEND=noninteractive apt-get install -y -qq "${missing[@]}" </dev/null >/dev/null
  step_changed=true
}

fetch_once() {
  local url="$1" dest="$2"
  [[ -s "$dest" ]] && return 0
  install -d -m 755 "$(dirname "$dest")"
  curl -fsSL "$url" -o "$dest"
  chmod 644 "$dest"
  step_changed=true
}

ensure_service() {
  local unit="$1"
  if ! systemctl is-enabled -q "$unit"; then
    systemctl enable -q "$unit"
    step_changed=true
  fi
  if ! systemctl is-active -q "$unit"; then
    systemctl start "$unit"
    step_changed=true
  fi
}

codename() {
  # shellcheck source=/dev/null
  (. /etc/os-release && echo "$VERSION_CODENAME")
}

step_base_packages() {
  begin
  apt_install ca-certificates curl gnupg jq unzip git
  finish packages "base tools"
}

step_token() {
  if [[ "$skip_token" == true ]]; then
    report skipped bws-token "--skip-token"
    return
  fi
  begin
  install -d -m 700 -o root -g root "$CONFIG_DIR"
  if [[ ! -s "$TOKEN_FILE" ]]; then
    local token=""
    if [[ -t 0 ]]; then
      printf 'Bitwarden Secrets Manager machine-account token: ' >&2
      IFS= read -rs token || true
      echo >&2
    else
      IFS= read -r token || true
    fi
    [[ -n "$token" ]] || die "no secrets-manager token on stdin and $TOKEN_FILE missing"
    (umask 077 && printf '%s' "$token" >"$TOKEN_FILE.tmp")
    mv "$TOKEN_FILE.tmp" "$TOKEN_FILE"
    unset token
    step_changed=true
  fi
  if [[ "$(stat -c '%a %U %G' "$TOKEN_FILE")" != "600 root root" ]]; then
    chown root:root "$TOKEN_FILE"
    chmod 600 "$TOKEN_FILE"
    step_changed=true
  fi
  if [[ -n "$bws_server_url" ]]; then
    write_file "$DEPLOY_ENV" 644 "BWS_SERVER_URL=$bws_server_url"
  fi
  finish bws-token "$TOKEN_FILE (600 root)"
}

step_timesync() {
  begin
  apt_install systemd-timesyncd
  # What `timedatectl set-ntp true` does, minus timedated: check and action on the same unit state.
  if ! systemctl is-enabled -q systemd-timesyncd; then
    systemctl enable -q --now systemd-timesyncd
    step_changed=true
  fi
  finish timesync "NTP on"
}

step_docker() {
  begin
  fetch_once https://download.docker.com/linux/ubuntu/gpg /etc/apt/keyrings/docker.asc
  write_file /etc/apt/sources.list.d/docker.sources 644 "Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: $(codename)
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: /etc/apt/keyrings/docker.asc"
  apt_install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
  ensure_service docker
  finish docker "Docker Engine + compose plugin"
}

step_tailscale() {
  begin
  local suite
  suite="$(codename)"
  fetch_once "https://pkgs.tailscale.com/stable/ubuntu/$suite.noarmor.gpg" /usr/share/keyrings/tailscale-archive-keyring.gpg
  write_file /etc/apt/sources.list.d/tailscale.list 644 \
    "deb [signed-by=/usr/share/keyrings/tailscale-archive-keyring.gpg] https://pkgs.tailscale.com/stable/ubuntu $suite main"
  apt_install tailscale
  ensure_service tailscaled
  finish tailscale "installed, tailscaled running"
}

step_tailscale_login() {
  if [[ "$skip_browser" == true ]]; then
    report skipped tailscale-login "--skip-browser"
    return
  fi
  begin
  if [[ "$(tailscale status --json | jq -r .BackendState)" != Running ]]; then
    echo "Open the URL below in a browser to add the Hub to the tailnet; waiting..." >&2
    tailscale up --ssh --hostname hub
    step_changed=true
  elif [[ "$(tailscale debug prefs | jq -r .RunSSH)" != true ]]; then
    tailscale set --ssh
    step_changed=true
  fi
  finish tailscale-login "logged in, Tailscale SSH on"
}

step_funnel() {
  if [[ "$skip_browser" == true ]]; then
    report skipped funnel "--skip-browser"
    return
  fi
  begin
  local target="http://127.0.0.1:$service_port/mcp"
  # shellcheck disable=SC2016
  # Exactly one HTTPS:443 site, Funnel on, one handler at /mcp proxying to the Service.
  local expected='
    ((.TCP // {}) | keys) == ["443"]
    and ((.Web // {}) | length) == 1
    and ((.Web | to_entries[0]) as $site
      | ($site.key | endswith(":443"))
      and (($site.value.Handlers // {}) | keys) == ["/mcp"]
      and $site.value.Handlers["/mcp"].Proxy == $target)
    and (((.AllowFunnel // {}) | to_entries | map(select(.value)) | length) == 1)'
  if ! tailscale serve status --json | jq -e --arg target "$target" "$expected" >/dev/null; then
    echo "If Funnel isn't enabled for the tailnet, tailscale prints a URL to enable it; waiting..." >&2
    tailscale serve reset
    tailscale funnel --bg --set-path /mcp "$target"
    step_changed=true
  fi
  finish funnel "443 /mcp -> $target only"
}

step_bws() {
  begin
  if [[ "$(bws --version 2>/dev/null || true)" != "bws $BWS_VERSION" ]]; then
    local tmp zip base
    tmp="$(mktemp -d)"
    zip="bws-$(uname -m)-unknown-linux-gnu-$BWS_VERSION.zip"
    base="https://github.com/bitwarden/sdk-sm/releases/download/bws-v$BWS_VERSION"
    curl -fsSL "$base/$zip" -o "$tmp/$zip"
    curl -fsSL "$base/bws-sha256-checksums-$BWS_VERSION.txt" -o "$tmp/sums.txt"
    (cd "$tmp" && grep " $zip\$" sums.txt | sha256sum -c --quiet -)
    unzip -q -o "$tmp/$zip" -d "$tmp"
    install -m 755 "$tmp/bws" /usr/local/bin/bws
    rm -rf "$tmp"
    step_changed=true
  fi
  finish bws "bws $BWS_VERSION"
}

step_ghcr_login() {
  if [[ "$skip_secrets" == true || "$skip_token" == true ]]; then
    report skipped ghcr-login "--skip-secrets/--skip-token"
    return
  fi
  begin
  local rc=0
  (
    if [[ -f "$DEPLOY_ENV" ]]; then
      set -a
      # shellcheck source=/dev/null
      . "$DEPLOY_ENV"
      set +a
    fi
    BWS_ACCESS_TOKEN="$(<"$TOKEN_FILE")"
    export BWS_ACCESS_TOKEN GHCR_USER
    # The inner shell expands GHCR_READ_TOKEN from the env bws injects, so it never
    # hits a command line. Docker keeps base64(user:token) in config.json: equal means
    # already logged in with the current token (exit 10); else (first run or rotated) log in.
    # shellcheck disable=SC2016
    bws run -- sh -c '
      want="$(printf "%s:%s" "$GHCR_USER" "$GHCR_READ_TOKEN" | base64 -w0)"
      have="$(jq -r ".auths[\"ghcr.io\"].auth // empty" /root/.docker/config.json 2>/dev/null || true)"
      [ "$want" = "$have" ] && exit 10
      printf %s "$GHCR_READ_TOKEN" | docker login ghcr.io -u "$GHCR_USER" --password-stdin >/dev/null'
  ) || rc=$?
  case "$rc" in
    0) step_changed=true ;;
    10) ;;
    *) die "ghcr login failed (exit $rc)" ;;
  esac
  finish ghcr-login "docker logged in to ghcr.io as $GHCR_USER with the current GHCR_READ_TOKEN"
}

step_deploy_timer() {
  if [[ "$skip_token" == true ]]; then
    report skipped deploy-timer "--skip-token"
    return
  fi
  begin
  local unit
  for unit in homelab-deploy.service homelab-deploy.timer; do
    write_file "/etc/systemd/system/$unit" 644 "$(cat "$REPO_ROOT/hub/systemd/$unit")"
  done
  if [[ "$step_changed" == true ]]; then
    systemctl daemon-reload
  fi
  ensure_service homelab-deploy.timer
  finish deploy-timer "homelab-deploy.timer every 5 min"
}

step_lid() {
  if [[ "$skip_hardware" == true ]]; then
    report skipped lid "--skip-hardware"
    return
  fi
  begin
  write_file /etc/systemd/logind.conf.d/10-homelab-lid.conf 644 "[Login]
HandleLidSwitch=ignore
HandleLidSwitchExternalPower=ignore
HandleLidSwitchDocked=ignore"
  if [[ "$step_changed" == true ]]; then
    systemctl kill -s HUP systemd-logind
  fi
  finish lid "lid switch ignored"
}

step_wifi() {
  if [[ "$skip_hardware" == true ]]; then
    report skipped wifi "--skip-hardware"
    return
  fi
  begin
  write_file /etc/NetworkManager/conf.d/99-homelab-wifi-powersave.conf 644 "[connection]
wifi.powersave = 2"
  if [[ "$step_changed" == true ]]; then
    systemctl reload NetworkManager
  fi
  local name type perms powersave pskflags found=false
  while IFS=: read -r name type; do
    [[ "$type" == 802-11-wireless ]] || continue
    found=true
    perms="$(nmcli -g connection.permissions connection show "$name")"
    powersave="$(nmcli -g 802-11-wireless.powersave connection show "$name")"
    if [[ -n "$perms" || ! "$powersave" =~ ^(2|disable) ]]; then
      nmcli connection modify "$name" connection.permissions "" 802-11-wireless.powersave 2
      step_changed=true
    fi
    pskflags="$(nmcli -g 802-11-wireless-security.psk-flags connection show "$name")"
    if [[ -n "$pskflags" && ! "$pskflags" =~ ^(0|none) ]]; then
      echo "warning: Wi-Fi '$name' keeps its password in a user keyring; re-enter it system-wide:" >&2
      echo "  sudo nmcli connection modify '$name' 802-11-wireless-security.psk-flags 0 802-11-wireless-security.psk <password>" >&2
    fi
  done < <(nmcli -t -f NAME,TYPE connection show)
  [[ "$found" == true ]] || echo "warning: no Wi-Fi connection found" >&2
  finish wifi "system-wide, power-save off"
}

step_battery() {
  local files
  shopt -s nullglob
  files=(/sys/class/power_supply/BAT*/charge_control_end_threshold)
  shopt -u nullglob
  if [[ ${#files[@]} -eq 0 ]]; then
    report skipped battery "kernel exposes no charge_control_end_threshold (expected on EliteBook 840 G1)"
    return
  fi
  begin
  local f lines=""
  for f in "${files[@]}"; do
    lines+="w $f - - - - $BATTERY_STOP_PERCENT"$'\n'
  done
  write_file /etc/tmpfiles.d/homelab-battery.conf 644 "${lines%$'\n'}"
  for f in "${files[@]}"; do
    if [[ "$(cat "$f")" != "$BATTERY_STOP_PERCENT" ]]; then
      systemd-tmpfiles --create /etc/tmpfiles.d/homelab-battery.conf
      step_changed=true
      break
    fi
  done
  finish battery "charge stops at $BATTERY_STOP_PERCENT%"
}

[[ $EUID -eq 0 ]] || die "run as root (sudo)"
[[ "$REPO_ROOT" == "$HUB_REPO_DIR" ]] || die "run from the checkout at $HUB_REPO_DIR (found $REPO_ROOT); the deploy units point there"

step_base_packages
step_token
step_timesync
step_docker
step_tailscale
step_tailscale_login
step_funnel
step_bws
step_ghcr_login
step_deploy_timer
step_lid
step_wifi
step_battery

echo "--- $changes step(s) changed"
