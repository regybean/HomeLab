#!/usr/bin/env bash
# Build an unattended Ubuntu 26.04 Desktop (minimal) ISO for the Hub, in podman.
#
#   build-iso.sh          build installer/build/hub-autoinstall.iso
#   build-iso.sh serve    serve the ISO on the LAN so another machine can download it
#   build-iso.sh clean    delete the ISO and every build file (they hold the Wi-Fi password)
#
# Inputs, prompted for when unset: HUB_WIFI_SSID, HUB_WIFI_PSK, HUB_PASSWORD
# (login and sudo password). HUB_SSH_PUBKEY_FILE defaults to ~/.ssh/id_rsa.pub.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
installer="$repo_root/installer"
build_dir="$installer/build"
iso="$build_dir/hub-autoinstall.iso"
cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/homelab"
release_url=https://releases.ubuntu.com/26.04
image=hub-iso-builder
port=8000

die() {
  echo "error: $*" >&2
  exit 1
}

ask_secret() {
  local var="$1" label="$2" value confirm
  [[ -n "${!var:-}" ]] && return
  [[ -t 0 ]] || die "$var is unset and there is no terminal to ask on"
  read -rsp "$label: " value
  echo >&2
  read -rsp "$label (again): " confirm
  echo >&2
  [[ "$value" == "$confirm" ]] || die "$label entries differ"
  [[ -n "$value" ]] || die "$label is empty"
  printf -v "$var" '%s' "$value"
  export "${var?}"
}

ask_plain() {
  local var="$1" label="$2" value
  [[ -n "${!var:-}" ]] && return
  [[ -t 0 ]] || die "$var is unset and there is no terminal to ask on"
  read -rp "$label: " value
  [[ -n "$value" ]] || die "$label is empty"
  printf -v "$var" '%s' "$value"
  export "${var?}"
}

base_iso() {
  local line name sha path
  line="$(curl -fsSL "$release_url/SHA256SUMS" | grep -E 'desktop-amd64\.iso$' | sort -V -k2 | tail -1)"
  [[ -n "$line" ]] || die "no desktop ISO listed at $release_url"
  sha="${line%% *}"
  name="${line##*\*}"
  path="$cache_dir/$name"
  mkdir -p "$cache_dir"
  if [[ "$(cat "$path.sha256" 2>/dev/null)" != "$sha" ]]; then
    echo "downloading $name to $cache_dir" >&2
    curl -fL -C - -o "$path" "$release_url/$name" >&2
    echo "$sha  $path" | shasum -a 256 -c - >&2 || die "checksum mismatch for $path"
    echo "$sha" >"$path.sha256"
  fi
  echo "$path"
}

build() {
  command -v podman >/dev/null || die "podman not found"
  local pubkey_file="${HUB_SSH_PUBKEY_FILE:-$HOME/.ssh/id_rsa.pub}"
  [[ -r "$pubkey_file" ]] || die "SSH public key not readable: $pubkey_file"
  HUB_SSH_PUBKEY="$(cat "$pubkey_file")"
  [[ "$HUB_SSH_PUBKEY" == ssh-* ]] || die "$pubkey_file does not look like an SSH public key"
  export HUB_SSH_PUBKEY

  ask_plain HUB_WIFI_SSID "Wi-Fi name (SSID)"
  ask_secret HUB_WIFI_PSK "Wi-Fi password"
  ask_secret HUB_PASSWORD "Hub login/sudo password for regan"

  local base
  base="$(base_iso)"
  echo "building $image container image" >&2
  podman build -q -t "$image" "$installer" >/dev/null

  mkdir -p "$build_dir"
  chmod 700 "$build_dir"
  podman run --rm \
    -e HUB_WIFI_SSID -e HUB_WIFI_PSK -e HUB_PASSWORD -e HUB_SSH_PUBKEY \
    -v "$installer:/installer:ro" \
    -v "$base:/base.iso:ro" \
    -v "$build_dir:/build" \
    "$image" /installer/repack.sh

  cat <<MSG

ISO ready: $iso ($(du -h "$iso" | cut -f1))
It holds the Wi-Fi password: keep it off cloud storage.

Next:
  1. Get it to the machine with balenaEtcher (not this Mac). On the same Wi-Fi:
       $installer/build-iso.sh serve
     then open the printed URL on that machine; Ctrl-C here when the download ends.
  2. Flash it to a USB stick with balenaEtcher.
  3. On the laptop: plug in the stick, power on, press F9, pick the USB stick.
     Install runs unattended, wipes the disk and reboots into Ubuntu. Remove the stick.
  4. Delete the ISO on the other machine, then run:
       $installer/build-iso.sh clean
MSG
}

serve() {
  [[ -s "$iso" ]] || die "no ISO at $iso; build it first"
  local ip
  ip="$(ipconfig getifaddr en0 2>/dev/null || hostname)"
  echo "download: http://$ip:$port/$(basename "$iso")   (Ctrl-C to stop)"
  podman run --rm -p "$port:$port" -v "$build_dir:/srv:ro" "$image" \
    python3 -m http.server "$port" --directory /srv
}

clean() {
  rm -rf "$build_dir"
  echo "deleted $build_dir"
}

case "${1:-build}" in
  build) build ;;
  serve) serve ;;
  clean) clean ;;
  *) die "usage: $(basename "$0") [build|serve|clean]" ;;
esac
