#!/usr/bin/env bash
# Make sure every .env.example key exists in Bitwarden Secrets Manager.
#
# Usage: scripts/secrets/seed.sh [--ha-helper CMD] [--ha-url URL] [--ha-user NAME] [< ghcr-token]
#        scripts/secrets/seed.sh rotate KEY [--ha-helper CMD ...] [< new-ghcr-token]
#
# Seeding never overwrites an existing secret; `rotate KEY` replaces one.
# - GATEWAY_APP_TOKEN, GATEWAY_CC_TOKEN: random, generated here.
# - GHCR_READ_TOKEN: read from stdin (hidden prompt on a tty), only when missing.
# - HA_ADMIN_PASSWORD, HA_TOKEN: random password, then CMD onboards HA and
#   creates a long-lived token: `CMD <ha-url> <user>`, password on stdin, token
#   on stdout. Without --ha-helper (or HA_TOKEN_HELPER) these are skipped.
# Output: `changed|ok|skipped <KEY> <detail>`, then `--- N secret(s) changed`.
# Never prints a secret value. Env: see lib.sh.
set -euo pipefail

# shellcheck source=scripts/secrets/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

ha_helper="${HA_TOKEN_HELPER:-}"
ha_url=http://hub.local:8123
ha_user=regan
rotate_key=""

usage() { sed -n '4,5p' "${BASH_SOURCE[0]}" | cut -c3-; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    rotate) rotate_key="${2:?rotate needs a KEY}"; shift ;;
    --ha-helper) ha_helper="$2"; shift ;;
    --ha-url) ha_url="$2"; shift ;;
    --ha-user) ha_user="$2"; shift ;;
    -h | --help) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
  shift
done

changes=0
skips=0
report() {
  echo "$1 $2 $3"
  case "$1" in
    changed) changes=$((changes + 1)) ;;
    skipped) skips=$((skips + 1)) ;;
  esac
}

random_secret() { openssl rand -hex 32; }

read_ghcr_token() {
  local token=""
  if [[ -t 0 ]]; then
    read -rsp "GHCR read token (classic PAT, read:packages): " token
    echo >&2
  else
    IFS= read -r token || true
  fi
  [[ -n "$token" ]] || die "GHCR_READ_TOKEN missing: pass it on stdin"
  printf '%s' "$token"
}

ha_token() {
  [[ -n "$ha_helper" ]] || die "HA_TOKEN needs --ha-helper"
  local token
  token="$(printf '%s' "$1" | "$ha_helper" "$ha_url" "$ha_user")" || die "HA helper failed"
  [[ -n "$token" ]] || die "HA helper printed no token"
  printf '%s' "$token"
}

secrets_init
existing="$(bws_list)"

# put KEY VALUE: create, or edit when the key exists.
put() {
  local id
  id="$(field_of "$existing" "$1" id)"
  if [[ -n "$id" ]]; then
    printf '%s' "$2" | bws_edit "$id"
  else
    printf '%s' "$2" | bws_create "$1"
  fi
}

has() { [[ -n "$(field_of "$existing" "$1" id)" ]]; }

# ensure KEY GENERATOR [ARGS]: create KEY from GENERATOR's output unless it exists.
ensure() {
  local key="$1" value
  shift
  if has "$key"; then
    report ok "$key" exists
    return
  fi
  value="$("$@")"
  put "$key" "$value"
  report changed "$key" created
}

ensure_ha() {
  if ! { has HA_ADMIN_PASSWORD && has HA_TOKEN; } && [[ -z "$ha_helper" ]]; then
    report skipped HA_ADMIN_PASSWORD "no --ha-helper"
    report skipped HA_TOKEN "no --ha-helper"
    return
  fi
  ensure HA_ADMIN_PASSWORD random_secret
  existing="$(bws_list)"
  ensure HA_TOKEN ha_token "$(field_of "$existing" HA_ADMIN_PASSWORD value)"
}

rotate() {
  local value
  case "$1" in
    GATEWAY_APP_TOKEN | GATEWAY_CC_TOKEN) value="$(random_secret)" ;;
    GHCR_READ_TOKEN) value="$(read_ghcr_token)" ;;
    HA_TOKEN)
      has HA_ADMIN_PASSWORD || die "HA_ADMIN_PASSWORD missing: run seed first"
      value="$(ha_token "$(field_of "$existing" HA_ADMIN_PASSWORD value)")"
      ;;
    HA_ADMIN_PASSWORD) die "rotate HA_ADMIN_PASSWORD in the HA UI, then edit it in Bitwarden" ;;
    *) die "unknown key: $1" ;;
  esac
  put "$1" "$value"
  report changed "$1" rotated
}

if [[ -n "$rotate_key" ]]; then
  rotate "$rotate_key"
else
  ensure GATEWAY_APP_TOKEN random_secret
  ensure GATEWAY_CC_TOKEN random_secret
  ensure GHCR_READ_TOKEN read_ghcr_token
  ensure_ha
fi

summary="--- $changes secret(s) changed"
((skips == 0)) || summary+=", $skips skipped"
echo "$summary"
