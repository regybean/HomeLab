# shellcheck shell=bash
# Sourced by seed.sh and qr.sh. bws and qrencode run in the secrets-tools image
# (Containerfile), so nothing is installed on the Mac, and secret values go in on
# stdin: they never appear on a host command line. Inside the container bws
# still gets the value as an argument (it has no stdin option); only the
# container sees that process.
#
# Env: BWS_ACCESS_TOKEN, BWS_PROJECT_ID (required); BWS_SERVER_URL (optional,
# e.g. https://vault.bitwarden.eu); SECRETS_RUNNER overrides the container
# command (tests use a fake).

SECRETS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SECRETS_IMAGE=localhost/homelab-secrets-tools:bws-2.1.0

die() {
  echo "error: $*" >&2
  exit 1
}

secrets_init() {
  [[ -n "${BWS_ACCESS_TOKEN:-}" ]] || die "BWS_ACCESS_TOKEN not set"
  [[ -n "${BWS_PROJECT_ID:-}" ]] || die "BWS_PROJECT_ID not set"
  command -v jq >/dev/null || die "jq not found"
  if [[ -n "${SECRETS_RUNNER:-}" ]]; then
    read -ra RUNNER <<<"$SECRETS_RUNNER"
    return
  fi
  local engine=podman
  command -v podman >/dev/null || engine=docker
  if ! "$engine" image inspect "$SECRETS_IMAGE" >/dev/null 2>&1; then
    echo "building $SECRETS_IMAGE (once)" >&2
    "$engine" build -q -t "$SECRETS_IMAGE" "$SECRETS_DIR" >/dev/null
  fi
  RUNNER=("$engine" run --rm -i -e BWS_ACCESS_TOKEN -e BWS_SERVER_URL "$SECRETS_IMAGE")
}

# JSON array of the project's secrets, values included: keep it in a variable.
bws_list() {
  "${RUNNER[@]}" bws secret list "$BWS_PROJECT_ID" -o json
}

# The value is read from stdin by the container's shell.
# shellcheck disable=SC2016
bws_create() {
  "${RUNNER[@]}" sh -c 'v="$(cat)"; exec bws secret create -o none "$1" "$v" "$2"' sh "$1" "$BWS_PROJECT_ID"
}

# shellcheck disable=SC2016
bws_edit() {
  "${RUNNER[@]}" sh -c 'v="$(cat)"; exec bws secret edit -o none --value "$v" "$1"' sh "$1"
}

# field_of <secrets-json> <key> <id|value>: empty when the key is absent.
field_of() {
  jq -r --arg k "$2" --arg f "$3" 'first(.[] | select(.key == $k) | .[$f]) // empty' <<<"$1"
}
