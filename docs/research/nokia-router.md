# Nokia G-240W-G router: HA presence, camera blocking, safe changes

Researched 2026-12-30. Specific to the Nokia G-240W-G GPON ONT/router in the flat. Generic HA router options are covered in `ha-inputs-health-router.md`.

## Summary

- **HA integration:** none. No official integration, HACS component, TR-064 or SNMP support found for G-240W-x. Closest project is `gpon-godmode` (Python, MIT-style CLI plus MCP server) for the sibling G-240W-F. It logs in as `userAdmin` and already has a `devices` command that lists LAN and Wi-Fi clients with an `Active` flag.
- **Presence from the router:** feasible but fragile. A small poller can read the device table from the web UI (`macfilter.cgi` on G-240W-F firmware). Login is a nonce plus RSA-1024/AES-128 scheme, which `gpon-godmode` already implements. Whether the G-240W-G firmware uses the same pages is unverified. Phone presence via HA companion app plus ping is simpler and more reliable.
- **Blocking the camera's internet:** the manual lists three router-side ways: Parental Control (by MAC, with a schedule), IP Filter (drop upstream for a LAN IP, needs firewall level "advanced") and MAC Filter (blocks the device from the network, not only the internet, so wrong tool).
- **Static IPs:** yes. Network > LAN has Static DHCP entries (MAC to IPv4), plus Primary/Secondary DNS for DHCP clients.
- **Account limits:** the user-facing `userAdmin` account cannot touch TR-069 (needs SuperAdmin per the Nokia manual for the sibling G-240W-J). Which other menus are hidden for `userAdmin` on this ISP's firmware is unverified. Check by logging in.
- **Risk:** low if you only touch LAN-side settings (static DHCP, parental control, IP filter). Do not touch WAN, GPON/LOID, VLAN, TR-069, firmware, or factory reset. The ISP can still push config over TR-069 and may overwrite changes.
- **Fallbacks:** HA companion app (SSID sensor and GPS) plus Ping for presence. For the camera: if the router can't block it, run it on a laptop hotspot with forwarding dropped. That only works if the laptop's Wi-Fi supports AP and client mode at once, or the laptop is wired to the router.

## 1. Integrations and community projects

- No HA integration or HACS component for Nokia G-240W-x turned up. Searches covered HA docs, the HA community, and GitHub (`gh search repos "G-240W"`, `"nokia ont"`).
- **gpon-godmode** ([github.com/bsiamer/gpon-godmode](https://github.com/bsiamer/gpon-godmode), active Nov 2026). Targets the G-240W-F (Algérie Télécom). It talks straight to the router's CGI endpoints over HTTP, with no browser automation. Features: status, a device list, optical levels, Wi-Fi channel, port forwards, DMZ, DHCP DNS, reboot. It ships a CLI, a REST daemon and an MCP server with 12 tools. Default user is `userAdmin`. Login details (from `src/gpon_godmode/client.py` and `crypto.py`):
  - GET `/`, scrape `var pubkey = '...'` (RSA PEM) and `var nonce = "..."` from the HTML.
  - Build `userhash`, `response` (SHA-256 of `user:pass`, then of that hash plus the nonce) and random `enckey`/`enciv`. AES-128-CBC encrypt the form, RSA PKCS1v15 encrypt the AES key, POST to `/login.cgi`.
  - Success is HTTP **299**. Writes need a `csrf_token` scraped from each page.
  - It reuses the session for 300 s and serialises requests with a lock.
  - Device list: GET `/macfilter.cgi`, parse `var device_cfg = [...]` for `HostName`, `IPAddress`, `MACAddress`, `Active`, `InterfaceType`.
- **ONTDash** ([github.com/Albonycal/ONTDash](https://github.com/Albonycal/ONTDash)). Flask UI for the G-2425G-A that works over SSH, not the web UI. Not useful here.
- **Config backup tools** ([thedroidgeek gist](https://gist.github.com/thedroidgeek/80c379aa43b71015d71da130f85a435a), [rajkosto gist](https://gist.github.com/rajkosto/e2b2455d457cc2be82dbb5c85e22d708)). These decrypt and repack `.cfg` backups. Commenters say newer firmware broke them. They're for unlocking settings, which is out of scope and risky on an ISP box.
- **TR-064 / UPnP IGD / SNMP:** nothing found for G-240W-G. The device's management protocol is TR-069 (ISP ACS and Nokia's cloud), per the [G-240W-G product guide p.39](https://www.manualslib.com/manual/1498485/Nokia-7368.html?page=39). UPnP can be toggled on some firmware (gpon-godmode turns it on for gaming), but HA's UPnP/IGD integration only gives WAN traffic counters, not presence.
- Older reverse-engineering of this family (telnet backdoor account, default AdminGPON credentials): [lsd.cat](https://lsd.cat/posts/2020-06-01-nokia-alcatel-ftth-gpon-g-240-w-reverse-engineering-wpa-keygen/). Mentioned only for context. Don't use it on an ISP-managed device.

## 2. Connected devices and a presence poller

- The web UI lists clients. In the G-240W-G guide, **Status > Home Networking** shows Ethernet and 2.4/5 GHz Wi-Fi sections. Its Local Devices table has status, connection type, device name, IP, hardware (MAC) address and IP allocation method ([p.80](https://www.manualslib.com/manual/1498485/Nokia-7368.html?page=80), [p.81](https://www.manualslib.com/manual/1498485/Nokia-7368.html?page=81)).
- **Python poller:** feasible. Copy `gpon-godmode`'s `login()` and `get_devices()` (about 100 lines, `httpx` plus `cryptography`). Poll every 60 s and publish to HA via MQTT or the REST API, or expose it through its MCP server for the agent.
  - First check that the firmware matches. Open `http://192.168.1.254`, view the page source, and look for `var pubkey` and `var nonce`. If they're missing, the firmware uses an older login form and the code needs adapting (unverified which applies).
  - The Wi-Fi client `Active` flag has the same weakness as nmap/ping: phones drop off Wi-Fi when they sleep.
- **Login quirks:**
  - Nonce plus RSA/AES login, CSRF on every write, success code 299 (see section 1).
  - Single-session or lockout behaviour is **unverified**. Forum folklore says only one admin web session works at a time on Nokia ONTs, and that a poller can kick you out of the browser UI. Plan for it: reuse one session, poll slowly, and pause the poller while you use the web UI.
  - TR-069 runs separately from web sessions, so a poller won't log out the ISP's remote management (inferred from the product guide, unverified).

## 3. Router features for the plan

All from the [G-240W-G product guide (7368 ISAM, rel 05.08.01a, Aug 2018)](https://www.manualslib.com/manual/1498485/Nokia-7368.html). Your ISP's firmware may hide some of these for `userAdmin`.

| Need | Where | Notes |
|---|---|---|
| Static IP for laptop and camera | Network > LAN, "Static DHCP Entry" (MAC + IPv4, Add) | [p.90](https://www.manualslib.com/manual/1498485/Nokia-7368.html?page=90), [p.91](https://www.manualslib.com/manual/1498485/Nokia-7368.html?page=91). The same page sets DHCP range, lease time and Primary/Secondary DNS. |
| Block camera internet (best) | Security > Parental Control | Pick device by MAC (or IPv4), days "Every Day", From/To times. Set to all day. [p.123-124](https://www.manualslib.com/manual/1498485/Nokia-7368.html?page=124). The manual doesn't say whether a rule blocks or allows, so test it. |
| Block camera internet (alt) | Security > IP Filter | "Drop for upstream", local IP = camera, remote = any, protocol all. Needs firewall level "advanced". [p.119](https://www.manualslib.com/manual/1498485/Nokia-7368.html?page=119) |
| MAC filter | Security > Mac Filter | Blocked/Allowed lists per Ethernet port or SSID. This stops the device joining the network at all, so it would also cut the camera off from the laptop. Don't use it for this. [p.118](https://www.manualslib.com/manual/1498485/Nokia-7368.html?page=118) |
| DNS | Network > LAN (DHCP DNS) and a DNS window | [p.91](https://www.manualslib.com/manual/1498485/Nokia-7368.html?page=91). Pi-hole guide for the sibling G-240W-B uses Network > LAN > Primary DNS ([pi-hole docs](https://github.com/pi-hole/docs/blob/master/docs/routers/nokia-G240WB.md)). |
| Firewall | Security > Firewall | Levels incl. "advanced" needed for IP filter. [p.116](https://www.manualslib.com/manual/1498485/Nokia-7368.html?page=116) |
| TR-069 | Network > TR-069 | ACS URL, periodic inform. Needs SuperAdmin, not `userAdmin` ([G-240W-J guide p.111](https://www.manualslib.com/manual/1854632/Nokia-7368.html?page=111)). Leave it alone. |

- Use IP-level blocking for the camera, not DNS. Per `alibaba-mini-cam.md`, these cams beacon to hardcoded IPs and fall back to TCP 443. Parental Control or an IP Filter on the camera's reserved IP covers that.
- Pair the camera via its app first, while it still has internet, then apply the block.

## 4. Risks on an ISP-managed ONT in a flat

- **TR-069 overwrite:** the ISP's ACS and Nokia's cloud manage the ONT over TR-069 ([p.39](https://www.manualslib.com/manual/1498485/Nokia-7368.html?page=39)). An ACS can rewrite any parameter on its periodic inform or after a firmware push. LAN-side settings like static DHCP and parental control are usually left alone, but your ISP's policy is unknown. A forum report on a G-240W-C says the ISP locks settings and re-pushes config on connect ([elektroda](https://www.elektroda.com/rtvforum/topic3558368.html), low authority).
- **Breaking service:** factory reset keeps LOID/SLID (the GPON identity) but wipes everything else ([p.156](https://www.manualslib.com/manual/1498485/Nokia-7368.html?page=156)). If the ISP config comes via ACS it should re-provision. If not, you lose internet until the ISP fixes it. It's your own unit, not a shared building device, so neighbours aren't affected (inferred: G-240W-G is a single-subscriber ONT).
- **Safe-change rules:**
  1. Log in as `userAdmin` only. Don't hunt for superadmin or AdminGPON credentials or unlock tools.
  2. Before changing anything, screenshot each page you touch and download a config backup if Maintenance offers one.
  3. Only touch: static DHCP entries, Parental Control, IP Filter, and (optionally) DHCP DNS.
  4. Never touch: WAN, GPON/LOID/SLID, VLAN, TR-069, firmware upgrade, LAN subnet or router IP, factory reset.
  5. One change at a time, then confirm internet still works.
  6. Re-check rules monthly, or after any ISP outage or firmware change, in case the ACS reverted them. The router poller could alert on a missing rule.
  7. Check your tenancy or ISP terms. Some building ISPs forbid changes. LAN-side tweaks are normal user features, though.

## 5. Router-agnostic fallbacks

### Presence

- **HA companion app (best for phones):** Android `wifi_connection`/`bssid` sensors update on network change (needs background or fine location permission). iOS `sensor.ssid`/`sensor.bssid` update on location change and periodically. Add GPS zones on top. [companion docs](https://companion.home-assistant.io/docs/core/sensors/)
- **Ping:** set up in the UI. Gives a binary sensor every 30 s, plus an optional device tracker (disabled by default) with `consider_home` defaulting to 180 s. It needs a static IP or DHCP reservation, so use the router's Static DHCP. [HA ping](https://www.home-assistant.io/integrations/ping/). Under rootless podman, ICMP may need `net.ipv4.ping_group_range` or host networking (unverified for this setup).
- **Nmap tracker:** set up in the UI. You give a CIDR, a minimum scan interval and raw nmap options. HA warns that phones turn Wi-Fi off when idle, so on its own it's unreliable. [HA nmap_tracker](https://www.home-assistant.io/integrations/nmap_tracker/)
- **Combine** companion app, ping and router poller on one `person` entity. HA marks the person home if any tracker says home.
- These are better than the router poller for "is the user here". The router poller's main extra value is the full client list (e.g. "unknown device joined").

### Camera internet blocking without router support

- **Laptop as gateway via DHCP: not feasible.** The router's DHCP hands out itself as gateway, and cheap A9/X5 cams usually have no setting for a static IP or gateway.
- **Laptop hotspot (feasible with conditions):** NetworkManager on Ubuntu can run a hotspot (`nmcli dev wifi hotspot`). The camera joins it, and an nftables rule drops forwarding from the hotspot subnet to the WAN while allowing camera to laptop traffic. This needs either:
  - the laptop wired to the router by Ethernet, so Wi-Fi is free for AP mode, or
  - a Wi-Fi card that supports AP and client mode at once (check `iw list`, "valid interface combinations").
  - Cost: the camera depends on the laptop being up, and the hotspot uses some power. NetworkManager "shared" mode normally NATs to the internet, so the nftables drop is required.
- **Cheap second router or travel router** with WAN unplugged as a camera-only network bridged to the laptop. This works but means buying hardware, which the user ruled out.
- **Guest Wi-Fi:** no. It isolates the camera from the laptop too.

## Open questions / unverified

- Does this G-240W-G firmware use the nonce plus RSA/AES `login.cgi` scheme and the `macfilter.cgi` device table like the G-240W-F? Check the login page source for `var pubkey`.
- Which menus does the ISP's `userAdmin` see? (Parental Control, IP Filter, Static DHCP, backup)
- Does Parental Control block by default, and does an all-day rule fully cut the camera's internet? Test by watching the camera's beacons or the vendor app going offline.
- Does a web session lock out others, or does polling kick you out of the browser UI?
- Does the ISP's ACS revert LAN-side changes? Recheck after a few days and after a reboot.
- Which UK ISP supplied it? That decides support policy and tenancy terms.
- Can the laptop's Wi-Fi run AP and client mode at once? Is it wired to the router?
- Does ICMP ping work from HA in rootless podman on this host?
