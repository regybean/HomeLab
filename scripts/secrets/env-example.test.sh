#!/usr/bin/env bash
# Every variable compose.yaml interpolates must be listed in .env.example.
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"

listed="$(grep -oE '^[A-Z][A-Z0-9_]*=' "$root/.env.example" | tr -d = | sort -u)"
needed="$(grep -vE '^[[:space:]]*#' "$root/compose.yaml" | grep -oE '\$\{[A-Z][A-Z0-9_]*' | cut -c3- | sort -u)"
missing="$(comm -23 <(echo "$needed") <(echo "$listed") | xargs)"

if [[ -n "$missing" ]]; then
  echo "FAIL: compose.yaml needs keys missing from .env.example: $missing"
  exit 1
fi
echo "env-example: ok"
