#!/usr/bin/env bash
# Runs inside the hub-iso-builder container: renders the config, validates it
# and repacks /base.iso into /build/hub-autoinstall.iso.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
base=/base.iso
build=/build
iso="$build/hub-autoinstall.iso"
umask 077

HUB_PASSWORD_HASH="$(printf '%s' "$HUB_PASSWORD" | openssl passwd -6 -stdin)"
export HUB_PASSWORD_HASH
unset HUB_PASSWORD

python3 "$here/render.py" "$build"

echo "validating autoinstall.yaml against the subiquity schema"
python3 - "$build/autoinstall.yaml" <<'PY'
import json, sys, yaml, jsonschema
schema = json.load(open("/opt/autoinstall-schema.json"))
jsonschema.validate(yaml.safe_load(open(sys.argv[1])), schema)
PY

xorriso -osirrox on -indev "$base" \
  -extract /boot/grub/grub.cfg "$build/grub.cfg" \
  -extract /casper/install-sources.yaml "$build/install-sources.yaml" 2>/dev/null
chmod u+w "$build/grub.cfg"

source_id="$(python3 -c 'import sys,yaml; print(yaml.safe_load(open(sys.argv[1]))["source"]["id"])' "$build/autoinstall.yaml")"
grep -qE "^\s*id: $source_id\$" "$build/install-sources.yaml" \
  || { echo "source id $source_id not on this ISO" >&2; exit 1; }

sed -i -E \
  -e 's/^set timeout=.*/set timeout=3/' \
  -e 's#^(\s*linux\s+/casper/\S*vmlinuz.*) ---#\1 autoinstall noprompt ---#' \
  "$build/grub.cfg"
grep -qE 'linux\s+/casper/\S*vmlinuz.* autoinstall ' "$build/grub.cfg" \
  || { echo "could not add autoinstall to grub.cfg" >&2; exit 1; }

echo "repacking ISO"
rm -f "$iso"
xorriso -indev "$base" -outdev "$iso" \
  -map "$build/autoinstall.yaml" /autoinstall.yaml \
  -map "$build/60-hub-wifi.yaml" /hub/60-hub-wifi.yaml \
  -map "$build/grub.cfg" /boot/grub/grub.cfg \
  -boot_image any replay >"$build/xorriso.log" 2>&1 \
  || { cat "$build/xorriso.log" >&2; rm -f "$iso"; exit 1; }
rm -f "$build/install-sources.yaml" "$build/xorriso.log"
