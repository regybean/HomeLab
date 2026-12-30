#!/usr/bin/env bash
# scripts/secrets/seed.sh against a fake bws (no Bitwarden account touched).
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

export PATH="$here/fake:$PATH"
export FAKE_BWS_DB="$tmp/db.json" FAKE_BWS_ARGV="$tmp/bws-argv" FAKE_RUNNER_ARGV="$tmp/runner-argv"
export FAKE_HA_PASSWORDS="$tmp/ha-passwords"
export FAKE_BWS_TOKEN="fake-access-token-$RANDOM" BWS_ACCESS_TOKEN
BWS_ACCESS_TOKEN="$FAKE_BWS_TOKEN"
export BWS_PROJECT_ID=proj-1 SECRETS_RUNNER="$here/fake/runner"
ghcr="ghp_fake$RANDOM$RANDOM"

failures=0
fail() {
  echo "FAIL: $*"
  failures=$((failures + 1))
}

seed() { "$here/seed.sh" --ha-helper "$here/fake/ha-helper" "$@"; }
snapshot() { jq -S 'sort_by(.key)' "$FAKE_BWS_DB"; }
value_of() { jq -r --arg k "$1" '.[] | select(.key == $k) | .value' "$FAKE_BWS_DB"; }
expected_keys="$(grep -oE '^[A-Z][A-Z0-9_]*=' "$root/.env.example" | tr -d = | sort)"

# 1. Empty project: seeding twice creates every .env.example key, then changes nothing.
seed <<<"$ghcr" >"$tmp/out1" 2>&1 || fail "first seed exited non-zero: $(cat "$tmp/out1")"
got_keys="$(jq -r '.[].key' "$FAKE_BWS_DB" | sort)"
[[ "$got_keys" == "$expected_keys" ]] || fail "keys after seed: $got_keys"
[[ "$(value_of GHCR_READ_TOKEN)" == "$ghcr" ]] || fail "GHCR_READ_TOKEN not the passed-in token"
(( $(value_of GATEWAY_APP_TOKEN | wc -c) > 40 )) || fail "GATEWAY_APP_TOKEN too short"
[[ "$(value_of GATEWAY_APP_TOKEN)" != "$(value_of GATEWAY_CC_TOKEN)" ]] || fail "app and cc tokens equal"
[[ "$(tail -n1 "$FAKE_HA_PASSWORDS")" == "$(value_of HA_ADMIN_PASSWORD)" ]] ||
  fail "HA onboarded with a password other than the stored one"
before="$(snapshot)"
seed </dev/null >"$tmp/out2" 2>&1 || fail "second seed exited non-zero: $(cat "$tmp/out2")"
[[ "$(snapshot)" == "$before" ]] || fail "second seed changed secrets"
grep -q -- '--- 0 secret(s) changed' "$tmp/out2" || fail "second seed output: $(cat "$tmp/out2")"

# 2. No secret value in output or on a host command line (the runner's argv).
for value in "$FAKE_BWS_TOKEN" $(jq -r '.[].value' "$FAKE_BWS_DB"); do
  for log in "$tmp/out1" "$tmp/out2" "$FAKE_RUNNER_ARGV"; do
    if grep -qF -- "$value" "$log"; then
      fail "a secret value appears in $(basename "$log")"
    fi
  done
done

# 3. rotate replaces one key and leaves the rest.
others() { jq -S --arg k "$1" '[.[] | select(.key != $k)] | sort_by(.key)' "$FAKE_BWS_DB"; }
for key in GATEWAY_APP_TOKEN HA_TOKEN GHCR_READ_TOKEN; do
  old="$(value_of "$key")" rest="$(others "$key")"
  seed rotate "$key" <<<"ghp_rotated$RANDOM" >"$tmp/out3" 2>&1 || fail "rotate $key: $(cat "$tmp/out3")"
  new="$(value_of "$key")"
  [[ -n "$new" && "$new" != "$old" ]] || fail "rotate $key did not replace it"
  [[ "$(others "$key")" == "$rest" ]] || fail "rotate $key changed other keys"
  [[ "$(jq --arg k "$key" '[.[] | select(.key == $k)] | length' "$FAKE_BWS_DB")" == 1 ]] ||
    fail "rotate $key duplicated it"
  ! grep -qF -- "$new" "$tmp/out3" "$FAKE_RUNNER_ARGV" || fail "rotate $key leaked the new value"
done
if seed rotate NOPE </dev/null >"$tmp/out4" 2>&1; then fail "rotate of an unknown key succeeded"; fi

[[ $failures -eq 0 ]] && echo "seed: ok"
exit "$failures"
