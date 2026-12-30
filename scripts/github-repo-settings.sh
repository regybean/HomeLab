#!/usr/bin/env bash
# One-off: repo security settings for #9. Idempotent. Needs `gh` logged in as a repo admin.
# Usage: scripts/github-repo-settings.sh [owner/repo]
set -euo pipefail

repo="${1:-regybean/HomeLab}"

gh api -X PATCH "repos/$repo" --input - >/dev/null <<'JSON'
{
  "allow_auto_merge": true,
  "security_and_analysis": {
    "secret_scanning": {"status": "enabled"},
    "secret_scanning_push_protection": {"status": "enabled"}
  }
}
JSON

gh api "repos/$repo" --jq '{
  allow_auto_merge,
  secret_scanning: .security_and_analysis.secret_scanning.status,
  push_protection: .security_and_analysis.secret_scanning_push_protection.status
}'
