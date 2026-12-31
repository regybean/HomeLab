#!/usr/bin/env bash
# End-to-end check of the installer kit with throwaway secrets.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
installer="$repo_root/installer"
build_dir="$installer/build"
image=hub-iso-builder

mkdir -p "${XDG_CACHE_HOME:-$HOME/.cache}/homelab"
# under $HOME so the podman machine can mount it
work="$(mktemp -d "${XDG_CACHE_HOME:-$HOME/.cache}/homelab/test.XXXXXX")"
trap 'rm -rf "$work"' EXIT

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

ssh-keygen -q -t ed25519 -N '' -C hub-test -f "$work/key"
psk="psk-$(openssl rand -hex 12)"
password="pw-$(openssl rand -hex 12)"
export HUB_WIFI_SSID="test ssid's \"net\""
export HUB_WIFI_PSK="$psk"
export HUB_PASSWORD="$password"
export HUB_SSH_PUBKEY_FILE="$work/key.pub"

echo "== build"
if ! "$installer/build-iso.sh" >"$work/build.log" 2>&1; then
  cat "$work/build.log" >&2
  fail "build failed"
fi
iso="$build_dir/hub-autoinstall.iso"
[[ -s "$iso" ]] || fail "no ISO at $iso"
grep -qF "$iso" "$work/build.log" || fail "build did not print ISO location"

echo "== no secret in logs or git"
for secret in "$psk" "$password"; do
  ! grep -qF "$secret" "$work/build.log" || fail "secret in build log"
  ! git -C "$repo_root" grep -qF "$secret" || fail "secret in tracked files"
done
for f in "$build_dir"/*; do
  git -C "$repo_root" check-ignore -q "$f" || fail "$f not gitignored"
done
[[ -z "$(git -C "$repo_root" status --porcelain -- "$build_dir")" ]] || fail "build dir shows in git status"

echo "== ISO contents"
podman run --rm -v "$build_dir:/build:ro" -v "$work:/out" "$image" \
  xorriso -osirrox on -indev /build/hub-autoinstall.iso \
  -extract /autoinstall.yaml /out/autoinstall.yaml \
  -extract /boot/grub/grub.cfg /out/grub.cfg \
  -extract /hub/60-hub-wifi.yaml /out/60-hub-wifi.yaml >/dev/null 2>&1 \
  || fail "ISO missing autoinstall files"
grep -qE 'linux\s+/casper/\S*vmlinuz.* autoinstall .*---' "$work/grub.cfg" || fail "grub lacks autoinstall arg"
grep -qF "$(cut -d' ' -f1-2 "$work/key.pub")" "$work/autoinstall.yaml" || fail "SSH key missing"
grep -qE '^\s+hostname: hub$' "$work/autoinstall.yaml" || fail "hostname not hub"
grep -qE '^\s+username: regan$' "$work/autoinstall.yaml" || fail "username not regan"
grep -qE '^\s+allow-pw: false$' "$work/autoinstall.yaml" || fail "SSH password auth not off"

echo "== Wi-Fi is system-wide in the installed system"
podman run --rm -v "$work:/w" "$image" bash -euo pipefail -c '
  mkdir -p /r/etc/netplan
  install -m 600 /w/60-hub-wifi.yaml /r/etc/netplan/
  netplan generate --root-dir /r
  cat /r/run/NetworkManager/system-connections/*.nmconnection
' >"$work/nm.txt" 2>&1 || { cat "$work/nm.txt" >&2; fail "netplan generate failed"; }
grep -qF "$psk" "$work/nm.txt" || fail "PSK not in NM profile"
grep -qF 'ssid=test ssid' "$work/nm.txt" || fail "SSID not in NM profile"
! grep -qE '^permissions=.+' "$work/nm.txt" || fail "NM profile is per-user"
! grep -qE '^autoconnect=false' "$work/nm.txt" || fail "NM profile not autoconnect"
! grep -qE '^psk-flags=[1-9]' "$work/nm.txt" || fail "PSK held by user agent"

echo "PASS"
