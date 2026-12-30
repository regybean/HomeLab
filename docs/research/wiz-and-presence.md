# WiZ and room presence

Researched 2026-12-30. Primary sources: WiZ help centre, pywizlight source, Home Assistant core source and docs.

## Direct answers

1. **API.** No public consumer cloud API. The usable API is the local UDP JSON protocol on port 38899 (`getPilot`, `setPilot`, `registration`, `syncPilot` push to port 38900). Python: pywizlight. Home Assistant has a local-push WiZ integration. **Catch:** newer firmware rejects unsigned `setPilot`. You need the per-home `udp_signing_key` exported from the WiZ app. Reads and push still work unsigned.
2. **SpaceSense.** Wi-Fi motion sensing done between bulbs. Needs at least 2 compatible bulbs (any WiZ bulb with Bluetooth, firmware 1.29.0+) in the same room on the same Wi-Fi channel, about 2 to 6 m apart. Motion is not a separate readable sensor value. It only shows up when a SpaceSense rule switches a light: the bulb's `syncPilot` push then carries `"src":"wfsens"`. Home Assistant (2026.6.0 and later) turns that into an occupancy `binary_sensor`.
3. **As a presence trigger.** Yes, indirectly. Set up a SpaceSense rule in the WiZ app that turns a light on when occupied and off when vacant, then listen to the push locally (HA or your own UDP listener) and trigger anything. Matter does not help: no WiZ source says SpaceSense is exposed over Matter, and the WiZ PIR motion sensor does not support Matter.
4. **Cheap alternatives.** LD2410 mmWave plus ESP32 with ESPHome (cheapest, local, detects a still person). Aqara FP2 (about £55 to £83 in the UK, zones, joins HA over HomeKit Controller). Phone presence through the HA companion app works at home level, not room level.
5. **Slow dim when in room, off when not.** Simplest: SpaceSense rule in the WiZ app for occupied/vacant, plus HA (or a small pywizlight script) for the scheduled dim, gated on the occupancy sensor. If SpaceSense proves flaky for a still person at a desk, add an LD2410 and drive everything from HA.

## WiZ API: cloud vs local

- No consumer cloud API found. WiZ Pro (commercial) has a documented API for building topology and control. https://docs.pro.wizconnected.com/ and https://faq.wizconnected.com/hc/en/5-wiz-pro-dashboard/faq/24-where-can-i-find-information-regarding-pro-apis
- Local protocol is JSON over UDP. Default port is 38899 (`PORT = 38899`). https://raw.githubusercontent.com/sbidy/pywizlight/master/pywizlight/bulb.py
- Messages (https://github.com/sbidy/pywizlight):
  - `{"method":"getPilot","params":{}}` returns current state.
  - `{"method":"setPilot","params":{"r":255,"g":255,"b":255,"dimming":50}}` sets state (also `temp`, `sceneId`, `state`).
  - `registration` with `phoneIp`, `phoneMac`, `register:true` asks the bulb to push `syncPilot` heartbeats and state changes to the host. pywizlight listens on `LISTEN_PORT = 38900` and re-registers periodically. https://raw.githubusercontent.com/sbidy/pywizlight/master/pywizlight/push_manager.py
  - Discovery is a UDP broadcast. CLI: `python -m pywizlight.cli discover|on|off|brightness|status`. https://github.com/sbidy/pywizlight
- `syncPilot` carries a `src` field. pywizlight exposes it via `get_source()`, has `PIR_SOURCE = "pir"`, and always forwards PIR and WiZmote button changes. https://raw.githubusercontent.com/sbidy/pywizlight/master/pywizlight/bulb.py

### Signed requests (newer firmware)

- Some newer firmware answers with `"env":"pro"` plus `hmac`. Unsigned `setPilot` then fails with `-32602 Invalid params`; a bad signature fails with `-32605 Security error`. Reads still work. https://github.com/sbidy/pywizlight
- The key is `udp_signing_key` (32 hex chars, one per home), taken from the WiZ app's "export home for local integration" JSON. Use `wizlight(ip, signing_key=...)`. Signature is base64 HMAC-SHA256 of the compact `params` JSON with `sigTs` added. The bulb rejects a `sigTs` older than about a minute, so the host clock must be right. https://github.com/sbidy/pywizlight
- WiZ app, Settings > Security: local comms on by default. "Only verified controls" accepts only messages signed with the home security key, which can be rotated. Turning local off blocks all local UDP. https://faq.wizconnected.com/hc/en/7-wiz-v2/faq/548-disabling-local-network-communication
- HA added a "Signing key" field to the WiZ config flow in PR #199026, merged 2026-12-30. Expect it in the next HA release (unverified which). https://github.com/home-assistant/core/pull/199026
- HA docs ask you to enable "Allow local" and "Allow all controls" under Security. https://www.home-assistant.io/integrations/wiz/

### Node/TS libraries

- `wikari` (npm 0.3.0, last published 2025-10): TS WiZ library. https://github.com/uditkarode/wikari
- `homebridge-wiz-lan` (npm 3.4.3, updated 2026-10): Homebridge plugin, useful as protocol reference. https://github.com/kpsuperplane/homebridge-wiz-lan
- Unverified: whether either supports signed requests. pywizlight does.

### Home Assistant WiZ integration

- IoT class: local push. Controls lights and sockets, effect speed `number`, power sensors on some socket and strip modules, and occupancy sensors linked to a device. https://www.home-assistant.io/integrations/wiz/

## SpaceSense

- Uses disturbance in Wi-Fi signal between compatible WiZ devices. No extra hardware. https://faq.wizconnected.com/hc/en/7-wiz-v2/section/144-automation-spacesense
- Roles: one "beacon" sends, "processors" analyse. https://faq.wizconnected.com/hc/en/7-wiz-v2/faq/495-what-do-the-terms-beacon-and-processor-mean
- At least 2 compatible lights per room. More lights means more processors and better accuracy. https://faq.wizconnected.com/hc/en/7-wiz-v2/faq/500-how-many-lights-do-i-need-to-enable-spacesense
- Compatible: all WiZ devices with Bluetooth, since firmware 1.29.0 (April 2023). Oldest Wi-Fi-only models are excluded. https://faq.wizconnected.com/hc/en/7-wiz-v2/faq/499-what-lights-do-i-need-to-enable-spacesense
- Placement: same room. Processors at least 2 m and at most about 6 m from the beacon. Beacon near the middle of the room. All devices on the same Wi-Fi channel (same mesh access point). https://faq.wizconnected.com/hc/en/7-wiz-v2/faq/501-are-there-any-setup-requirements
- Sensitivity is set in the app (Automation > SpaceSense). Calibration depends on placement. https://faq.wizconnected.com/hc/en/7-wiz-v2/faq/502-what-settings-can-you-adjust-in-spacesense and https://faq.wizconnected.com/hc/en/7-wiz-v2/faq/1142-how-can-i-calibrate-spacesense-to-the-right-sensitivity
- WiZ pitches it for "functional" rooms (kitchen, garage, corridor). https://faq.wizconnected.com/hc/en/7-wiz-v2/faq/503-what-are-the-best-use-cases-for-spacesense

### How motion is exposed

- Locally: only through `syncPilot` pushes after a SpaceSense rule changes a light. Bulbs report `"src":"wfsens"` (WiZ PIR sensor reports `"src":"pir"`). https://github.com/home-assistant/core/pull/166799
- HA: `OCCUPANCY_SOURCES = frozenset({PIR_SOURCE, "wfsens"})`. The binary sensor (`device_class: occupancy`) takes the light's on/off state whenever the push source is in that set. https://raw.githubusercontent.com/home-assistant/core/dev/homeassistant/components/wiz/const.py and https://raw.githubusercontent.com/home-assistant/core/dev/homeassistant/components/wiz/binary_sensor.py
- The `wfsens` fix merged 2026-05-07 and is in HA 2026.6.0 and later (git compare). Before that, SpaceSense never created the sensor. https://github.com/home-assistant/core/pull/166799
- HA caveats: the sensor appears only after the first motion event. The rule must turn a device on when occupied and off when vacant. Manual control disables the sensor for 30 minutes by default. https://www.home-assistant.io/integrations/wiz/
- No standalone getter for motion state found in pywizlight or HA. You infer it from the light state plus `src`.
- WiZ cloud: no consumer API, so no.

### Latency and reliability

- Not documented by WiZ. Unverified.
- One HA community report of WiZ occupancy sensors vanishing (no fix posted). https://community.home-assistant.io/t/wiz-integration-occupancy-sensors-gone/767886
- Wi-Fi sensing detects movement. Unverified: whether it holds "occupied" for a person sitting still at a desk. This is the main risk for a home office.

## Using SpaceSense as a trigger

- Pattern: WiZ app SpaceSense rule switches one bulb on (occupied) and off (vacant). HA occupancy sensor, or your own listener on UDP 38900 filtering `src == "wfsens"`, fires the webhook or automation.
- Side effect: the "signal" bulb must actually turn on and off. Pick a bulb where that is acceptable, or have the follow-up automation set the level you want.
- WiZ Motion Sensor (PIR accessory) is another source (`src: "pir"`), but it does not support Matter. https://faq.wizconnected.com/hc/en/7-wiz-v2/faq/531-do-all-wiz-devices-support-matter/
- Matter: WiZ lights and plugs made after Q2 2021 support Matter. https://faq.wizconnected.com/hc/en/7-wiz-v2/faq/531-do-all-wiz-devices-support-matter/ No source found saying SpaceSense is exposed as a Matter occupancy sensor. Treat as no.

## Cheap presence alternatives

- **LD2410 / LD2410B / LD2410C + ESP32, ESPHome.** Exposes `has_target`, `has_moving_target`, `has_still_target`. Tunable hold timeout (default 5 s). Fully local. https://esphome.io/components/sensor/ld2410/ HA also has a BLE integration for the LD2410 BLE variant (no ESP32 needed). https://www.home-assistant.io/integrations/ld2410_ble/ Cost: unverified, typically a few pounds per module plus an ESP32 board.
- **Aqara FP2.** mmWave with zones. UK prices seen £54 to £83 (RRP £82.99). https://pricespy.co.uk/home-interior/sensors-sirens/aqara-presence-sensor-fp2--p7324481 Usual HA route is HomeKit Controller, local after setup. Community reports of connection breakage after updates. https://community.home-assistant.io/t/aqara-fp2-presence-sensor/564481?page=5 Matter support: unverified.
- **Phone (HA companion app).** Zone level (home/away), not room level. iOS iBeacon support only for zone entry. Android background updates every 1 to 3 minutes. https://companion.home-assistant.io/docs/core/location/ Good for "off when I leave home", not for "in the bedroom".
- **Camera.** Not researched in depth. Adds privacy and compute cost; the budget excludes local models.

## Slow dim on schedule when present

Simplest path:

1. Run HA (or a small Python service using pywizlight with the signing key).
2. In the WiZ app, create a SpaceSense rule: occupied turns bulb X on, vacant turns it off. This gives HA `binary_sensor.<bulb>_occupancy`.
3. HA automation at the scheduled time: if occupied, step brightness down over N minutes (`light.turn_on` with `transition`, or a repeat loop of small `brightness_step` changes). Unverified: whether WiZ honours HA `transition`; a loop is the safe choice.
4. Automation: occupancy off for M minutes turns all room lights off.
5. If SpaceSense drops out while you sit still, add an LD2410 and use it as the occupancy source instead.

## Open questions / unverified

- Which firmware versions enforce signed `setPilot`. Do the owner's bulbs need the key? Test with `getPilot` and an unsigned `setPilot`.
- Which HA release ships the signing key field (PR merged 2026-12-30).
- SpaceSense detection latency and hold time for a still person.
- Whether the SpaceSense vacant timeout is configurable in the app.
- Whether `wikari` or `homebridge-wiz-lan` support signing.
- Whether the PS5 link to WiZ conflicts with SpaceSense rules or HA control.
- LD2410 + ESP32 current UK prices.
