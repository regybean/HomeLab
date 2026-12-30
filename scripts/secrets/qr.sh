#!/usr/bin/env bash
# Show one secret from Bitwarden Secrets Manager as a terminal QR code (or, with
# --text, as plain text). The only scripts that deliberately reveal a secret.
#
# Usage: scripts/secrets/qr.sh KEY [--text]    e.g. GATEWAY_APP_TOKEN for the phone
# Env: see lib.sh.
set -euo pipefail

# shellcheck source=scripts/secrets/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

key="${1:?usage: $0 KEY [--text]}"
secrets_init
value="$(field_of "$(bws_list)" "$key" value)"
[[ -n "$value" ]] || die "$key not found in project $BWS_PROJECT_ID"

if [[ "${2:-}" == --text ]]; then
  printf '%s\n' "$value"
else
  printf '%s' "$value" | "${RUNNER[@]}" qrencode -t ansiutf8
fi
