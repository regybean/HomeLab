#!/usr/bin/env bash
# Slow full check: build an ISO with a throwaway key, install it unattended in
# an x86 QEMU VM inside podman, boot the result and SSH in with that key.
# Overwrites installer/build/ and cleans it at the end. Takes a long time on an
# arm64 Mac (no KVM, so QEMU emulates x86).
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
installer="$repo_root/installer"
build_dir="$installer/build"
vm_dir="${XDG_CACHE_HOME:-$HOME/.cache}/homelab/vm"
image=hub-vm-test

rm -rf "$vm_dir"
mkdir -p "$vm_dir"
ssh-keygen -q -t ed25519 -N '' -C hub-vm-test -f "$vm_dir/key"

HUB_WIFI_SSID=vm-test HUB_WIFI_PSK="psk-$(openssl rand -hex 12)" \
  HUB_PASSWORD="pw-$(openssl rand -hex 12)" HUB_SSH_PUBKEY_FILE="$vm_dir/key.pub" \
  "$installer/build-iso.sh" >/dev/null

podman build -q -t "$image" -f - "$installer" >/dev/null <<'CONTAINERFILE'
FROM docker.io/library/ubuntu:26.04
RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    qemu-system-x86 qemu-utils ovmf openssh-client netcat-openbsd \
 && rm -rf /var/lib/apt/lists/*
CONTAINERFILE

podman run --rm -v "$build_dir:/build:ro" -v "$vm_dir:/vm" "$image" bash -euo pipefail -c '
  qemu() {
    qemu-system-x86_64 -machine q35 -accel tcg,thread=multi -cpu max -smp 4 -m 6144 \
      -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
      -drive if=pflash,format=raw,file=/vm/OVMF_VARS.fd \
      -drive file=/vm/disk.qcow2,if=virtio,format=qcow2 \
      -nic user,model=virtio-net-pci,hostfwd=tcp::2222-:22 \
      -display none -monitor unix:/vm/mon.sock,server,nowait "$@"
  }
  cp /usr/share/OVMF/OVMF_VARS_4M.fd /vm/OVMF_VARS.fd
  qemu-img create -q -f qcow2 /vm/disk.qcow2 40G

  echo "installing (QEMU exits when the installer reboots)"
  timeout 8h bash -c "$(declare -f qemu); qemu -cdrom /build/hub-autoinstall.iso -boot once=d -serial file:/vm/install.log -no-reboot"

  echo "booting installed system"
  qemu -serial file:/vm/boot.log -daemonize -pidfile /vm/qemu.pid
  ssh_opts=(-i /vm/key -p 2222 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10)
  for _ in $(seq 180); do
    ssh "${ssh_opts[@]}" -o BatchMode=yes regan@localhost true 2>/dev/null && break
    sleep 20
  done
  ssh "${ssh_opts[@]}" -o BatchMode=yes regan@localhost "
    set -e
    echo host=\$(hostname)
    echo ssh=\$(systemctl is-active ssh)
    echo avahi=\$(systemctl is-active avahi-daemon)
    echo tz=\$(timedatectl show -p Timezone --value)
    ls -l /etc/netplan
  "
  if ssh "${ssh_opts[@]}" -o BatchMode=yes -o PubkeyAuthentication=no regan@localhost true 2>/vm/pw.txt; then
    echo "password login allowed" >&2; exit 1
  fi
  grep -q "Permission denied (publickey)" /vm/pw.txt || { cat /vm/pw.txt >&2; exit 1; }
  echo "password auth=off"
  kill "$(cat /vm/qemu.pid)"
'
"$installer/build-iso.sh" clean
echo PASS
