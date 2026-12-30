"""Render the autoinstall config and the installed system's Wi-Fi netplan from env vars."""

import os
import sys
from pathlib import Path

import yaml


def network(ssid: str, psk: str) -> dict:
    return {
        "version": 2,
        "renderer": "NetworkManager",
        "ethernets": {
            "any-ethernet": {"match": {"name": "en*"}, "dhcp4": True, "optional": True},
        },
        "wifis": {
            "hub-wifi": {
                "match": {"name": "wl*"},
                "dhcp4": True,
                "access-points": {ssid: {"password": psk}},
            },
        },
    }


def autoinstall(net: dict, password_hash: str, pubkey: str) -> dict:
    return {
        "version": 1,
        "source": {"id": "ubuntu-desktop-minimal"},
        "locale": "en_GB.UTF-8",
        "keyboard": {"layout": "gb"},
        "timezone": "Europe/London",
        "identity": {
            "realname": "Regan",
            "username": "regan",
            "hostname": "hub",
            "password": password_hash,
        },
        "ssh": {"install-server": True, "allow-pw": False, "authorized-keys": [pubkey]},
        "network": net,
        "storage": {"layout": {"name": "direct"}},
        "packages": ["openssh-server", "avahi-daemon"],
        "late-commands": [
            "install -m 600 -o root -g root /cdrom/hub/60-hub-wifi.yaml"
            " /target/etc/netplan/60-hub-wifi.yaml",
        ],
        "shutdown": "reboot",
    }


def main() -> None:
    out = Path(sys.argv[1])
    env = os.environ
    net = network(env["HUB_WIFI_SSID"], env["HUB_WIFI_PSK"])
    config = autoinstall(net, env["HUB_PASSWORD_HASH"], env["HUB_SSH_PUBKEY"].strip())
    (out / "60-hub-wifi.yaml").write_text(yaml.safe_dump({"network": net}, sort_keys=False))
    (out / "autoinstall.yaml").write_text(yaml.safe_dump(config, sort_keys=False))


if __name__ == "__main__":
    main()
