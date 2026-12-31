#!/usr/bin/env bash
# Checks scripts/hub-bootstrap.sh passes HUB_REPO_URL/HUB_REPO_REF to the Hub as single
# words, never as shell code: the remote command runs locally with stub ssh/sudo/git.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/home"

cat >"$tmp/bin/ssh" <<'STUB'
#!/usr/bin/env bash
printf '%s' "${@: -1}" >"$STUB_DIR/remote-cmd"
STUB
cat >"$tmp/bin/sudo" <<'STUB'
#!/usr/bin/env bash
while [[ "$1" != bash ]]; do shift; done
exec "$@"
STUB
cat >"$tmp/bin/git" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$@" >>"$STUB_DIR/git-args"
STUB
chmod +x "$tmp/bin/"*

url="/srv/home lab's repo"
ref="main; touch $tmp/pwned"
HOME="$tmp/home" STUB_DIR="$tmp" PATH="$tmp/bin:$PATH" HUB_REPO_URL="$url" HUB_REPO_REF="$ref" \
  "$REPO_ROOT/scripts/hub-bootstrap.sh" </dev/null >/dev/null
# Remote login shell: bash, as on the Hub. exec of hub-setup.sh fails here; only git matters.
STUB_DIR="$tmp" PATH="$tmp/bin:$PATH" bash -c "$(cat "$tmp/remote-cmd")" </dev/null >/dev/null 2>&1 || true

[[ ! -e "$tmp/pwned" ]] || { echo "FAIL: HUB_REPO_REF ran as code"; exit 1; }
grep -qxF -- "$url" "$tmp/git-args" || { echo "FAIL: repo URL split or mangled"; cat "$tmp/git-args"; exit 1; }
grep -qxF -- "origin/$ref" "$tmp/git-args" || { echo "FAIL: ref split or mangled"; cat "$tmp/git-args"; exit 1; }
echo "PASS: repo URL and ref reach the Hub as single words"
