# HA inputs: phone sensors, health, alarm, router, laptop health, Assist chat

Researched 2026-12-30 for `docs/plan/features.md`. Hub is HA Container on the Ubuntu laptop, phone is an iPhone 15 (UK). Unverified items are marked **(unverified)**.

## Summary

1. **iOS app sensors.** iOS has location/zones, `battery_level`, `battery_state` (Charging / Not Charging / Full), pedometer (`steps`, `distance`, `floors_ascended/descended`, `average_active_pace`, `activity`), `binary_sensor.focus` (on/off only), `ssid`, `bssid`, `connection_type` and `last_update_trigger`. `sensor.next_alarm` is **Android only**. iOS decides when background updates happen, so phone sensors lag. Shortcuts automations are the fast path.
2. **New since 2026.8/2026.9: Apple Health sensors in the HA iOS app (Labs, free).** About 29 sensors: health steps, distance, active energy, exercise minutes, heart rate, resting HR, HRV, last night's sleep duration and stages, stand hours (beta, 2026.11+, needs a Watch). iOS wakes the app when new Health data arrives, at most one update every 30 s. No workouts, and history only starts when you turn a sensor on. This replaces the "Find Health Samples" Shortcut idea for almost everything.
3. **Pre-alarm sunrise.** Nothing on iOS gives HA the next alarm for free. Best setup: a Shortcut reads the next alarm (or sleep alarm) and writes it to `input_datetime.next_alarm`. It runs on "Clock app closed", "Wind Down begins" and a daily 22:00 Time of Day trigger, all set to run without asking. HA then ramps the WiZ bulbs in 5-minute steps from alarm minus 30 min. As a safety net, "Alarm goes off" / "Waking Up" runs a "lights full" script. A schedule helper you edit by voice or on the dashboard is the zero-Shortcut alternative.
4. **Charging at night.** Use the Shortcuts "Charger connected / disconnected" automation, which runs instantly and without confirmation, to call an HA script. Treat it as one vote towards sleep alongside the time window, the room being dark and the camera's lying/sleeping label. Don't rely on `battery_state` alone because it lags.
5. **Routers.** HA core supports: BT Smart Hub 1/2 (legacy YAML, presence only), Sky Hub (UI, presence only), Virgin Media Hub 3 (Arris TG2492LG, older model only; no Hub 4/5 integration found), FRITZ!Box (presence, connectivity, per-device internet on/off), Netgear (presence, per-device "Allowed on Network", internet status), ASUSWRT (presence and stats, no block switch), plus UniFi and OpenWrt. TP-Link Deco is HACS only, and the main repo is in maintenance mode. **Router-agnostic fallback: the Ping integration** (phone, camera, laptop, 1.1.1.1), with nmap tracker as an option. Blocking the M1's internet stays a one-off router UI job unless the router is FRITZ!Box or Netgear.
6. **Laptop health.** The System Monitor integration (core, UI setup) covers CPU %, load, RAM, swap, disk, CPU temperature, network, uptime, processes, and **laptop battery plus a charging binary sensor**. Inside a container it sees the container's view: CPU, RAM and temperature are host-wide, but disk needs a bind mount, and network needs `network_mode: host`, which HA Container wants anyway. Battery on discharge is a free power-cut alarm.
7. **Assist chat.** The OpenRouter integration is a conversation agent. You can type to Assist in the iOS app, and it can also be opened from Control Center, a widget, or the "Assist in app" / "Assist prompt" Shortcut actions. HA's **MCP client integration** can hand our FastMCP gateway's tools to that agent, but its docs only mention OAuth, so a bearer-token gateway needs an unauthenticated internal listener **(unverified)**. "Assist prompt" (dictate, prompt, speak) is a ready-made F3.2b fallback with no custom endpoint.

## 1. HA iOS companion app sensors

Source: https://companion.home-assistant.io/docs/core/sensors

| Sensor | iOS | Notes |
| --- | --- | --- |
| `device_tracker` + zones | Yes | Geofences for every HA zone, with enter/exit sent to HA. "Zone Name Only" mode sends just `home`/zone/`not_home`. iBeacon can replace GPS for enter only. https://companion.home-assistant.io/docs/core/location |
| `sensor.battery_level` | Yes | 0 to 100 |
| `sensor.battery_state` | Yes | Charging, Not Charging, Full. Low Power Mode attribute |
| `sensor.steps` | Yes | Pedometer (Core Motion) |
| `sensor.distance` | Yes, iOS only | Metres since midnight |
| `sensor.floors_ascended` / `floors_descended` | Yes, iOS only | |
| `sensor.average_active_pace` | Yes, iOS only | m/s |
| `sensor.activity` | Yes | Activity type, needs Motion permission |
| `binary_sensor.focus` | Yes (not Android) | On/off only, not which Focus. Breaks if HA is on the Focus's allowed notifications list |
| `sensor.next_alarm` | **No, Android only** | Confirmed |
| `sensor.ssid`, `sensor.bssid` | Yes | "Not Connected" when off Wi-Fi |
| `sensor.connection_type` | Yes | Wi-Fi, Cellular, No Connection |
| `sensor.last_update_trigger` | Yes | Manual, Launch, Periodic, Significant Location Change, Geographic Region Entered/Exited, Push Notification, Background Fetch, Siri, iBeacon Region Entered, Registration, Signaled |
| `sensor.geocoded_location`, `sensor.storage` | Yes | |
| Apple Health sensors | Yes, iOS only, Labs | See section 3 |

**Update timing on iOS.** Updates are sent when location changes, periodically while the app is open, on pull to refresh, in the background "at a rate iOS chooses", from the "Update sensors" / "Update location" Shortcut actions, and on push. With Local Push (app 2022.6+), periodic updates also happen on home Wi-Fi. Significant location change wakes the app "once every 15 minutes, at minimum", and accuracy depends on cell tower density. Since 2025.5, some sensors are off by default, so check each one in app settings. All sensors stop working if location is off.

**Plan impact.**
- `person` home/away from the app's zone tracker is a good second input next to the camera.
- Pair it with a Ping tracker on the phone (section 5) so arriving home is caught quickly on Wi-Fi.
- Minimum app version is iOS 16.4 from companion 2026.8.0. The iPhone 15 is fine. https://www.home-assistant.io/blog/2026/07/07/companion-app-changing-support-for-apple-platforms/

## 2. Next alarm and the WiZ sunrise

**What iOS offers**
- Shortcuts automation triggers. Alarm: goes off, is snoozed, is stopped, any alarm. Sleep: Wind Down begins, Bedtime begins, Waking Up. Sleep triggers need a sleep schedule in Health. https://support.apple.com/guide/shortcuts/apd932ff833f/ios
- Time of Day, Alarm, Sleep, Charger, Battery Level, App, Wi-Fi, Arrive/Leave and Do Not Disturb can all run automatically, with no confirmation and no notification. https://support.apple.com/guide/shortcuts/apdfbdbd7123/
- Reading the alarm time. The "Get All Alarms" action returns Clock alarms, and time and repeat can be read from a variable. https://matthewcassinelli.com/actions/get-all-alarms/ Community limits:
  - It doesn't tell enabled alarms from disabled ones.
  - Skipped alarms still get picked.
  - One-off alarms have no date.
  - The sleep-schedule alarm has been missing from the list in some iOS versions.
  - Sources: https://community.home-assistant.io/t/sync-next-ios16-alarm-clock-in-ha-with-shortcuts-and-companion-app/494726 and https://developer.apple.com/forums/thread/739452
- Sleep alarm path. A community Shortcut reads the sleep (Wake Up) alarm and writes it to an HA `input_datetime` with the HA app's action. It's triggered by Wind Down begins or by closing the Clock or Health app. An August 2026 reply says it works again, and points to a newer thread for "iOS 26 sleep alarm, companion app 2026.7+". https://community.home-assistant.io/t/sync-ios-17-sleep-alarm-to-ha/622297 **(Exact iOS 26 actions unverified.)**
- The HA app's Shortcuts actions are "Perform action" (any HA action, returns JSON), "Update sensors", "Update location", "Render template", "Run script", "Assist prompt", "Assist in app" and others. "Fire Event" is deprecated. https://companion.home-assistant.io/docs/integrations/siri-shortcuts
- Alarms made by third-party apps with AlarmKit may not fire the "is stopped" trigger. https://developer.apple.com/forums/thread/829593 (forum report)

**Recommendation (most reliable to least)**
1. **HA owns the wake time.** Use a `schedule` or `input_datetime` helper per weekday, set by voice or on the dashboard. The phone alarm stays manual. Nothing can break on iOS, but you set the time twice.
2. **Shortcut sync (recommended default).** One Shortcut reads the next alarm, or the sleep alarm if you use a Sleep schedule, and runs "Perform action" `input_datetime.set_datetime` on `input_datetime.next_alarm`. Triggers:
   - Clock app closed
   - Wind Down begins
   - Time of Day 22:00 daily
   - All set to run without asking.
   - HA ignores the value if it's in the past or more than 24 h ahead.
3. **The HA automation.** At `next_alarm - 30 min`, step brightness and colour temperature every 5 minutes, because WiZ in HA ignores `transition` (see F1.2). Skip it if nobody is home or `auto_lights` is off.
4. **Safety net.** Use "Alarm goes off" (any) and "Waking Up" to run a "lights full" script in HA. There's no fade, but it always fires on time.

A sleep schedule in Health is the cleanest source, because "Waking Up" and "Wind Down" then fire too, and the alarm time is regular.

## 3. Health data

**Free, native: HA iOS app Apple Health sensors (Labs).** https://companion.home-assistant.io/docs/core/sensors
- Every sensor starts off, and you turn on each one. Apple never tells apps whether access was granted.
- "iOS wakes the app when Apple Health records new data for a sensor you turned on, even when the app is not running." Updates are sent at most every 30 s. The last value is kept while the phone is locked.
- Activity:
  - Since midnight: `sensor.health_steps`, `sensor.walking_running_distance`, `sensor.active_energy`, `sensor.resting_energy`, `sensor.flights_climbed`, `sensor.exercise_time`.
  - Beta, app 2026.11+, Watch needed: `sensor.stand_hours`, `sensor.stand_goal`, `sensor.exercise_goal`. `sensor.move_goal` is also beta.
- Heart: `sensor.heart_rate` (last 24 h), `sensor.resting_heart_rate`, `sensor.walking_heart_rate_average`, `sensor.heart_rate_variability` (7 days).
- Sleep, last night: `sensor.sleep_duration`, `sensor.in_bed`, `sensor.awake`, `sensor.core_sleep`, `sensor.deep_sleep`, `sensor.rem_sleep`. Stages need a source that records them, such as an Apple Watch. `in_bed` stays unavailable with a Watch only.
- Others: weight, body fat, respiratory rate, blood oxygen, VO2 max, water and more.
- Not included: workouts. History starts the day a sensor is turned on. https://community.home-assistant.io/t/apple-health-home-assistant-beyond-the-companion-apps-sensors-workouts-full-history-mqtt-rest-182-types/1026322
- It shipped in app 2026.8 / 2026.9, with sleep sensors added in 2026.9.1. https://www.iphone-ticker.de/schlafdaten-fuer-automationen-home-assistant-erweitert-apple-health-286073/

**Shortcuts "Find Health Samples" on a Time of Day automation.** Time of Day runs without confirmation (see section 2). Health data is encrypted while the iPhone is locked, so a run at night while locked may fail or return nothing **(unverified, community knowledge)**. Not needed now, apart from workouts.

**Paid options.**
- Healthcove: free browsing; HA/MQTT/REST automations are a one-off $14.99. It adds workouts and about 150 more types. See the link above; the post is by the app's developer.
- Health Auto Export: a paid subscription **(price unverified)**.
- Neither is needed.

**Useful for the plan.**
- `sensor.sleep_duration` and the stages: cross-check F5.5's camera sleep log, and show last night's sleep on the today tile.
- `sensor.health_steps`: add a "low steps by 18:00" input to the nudges, as one alert only.
- `sensor.stand_hours` (Watch only): an extra input for the desk-work nudge.
- `sensor.resting_heart_rate` / HRV: trend tile only, no alerts.
- Workouts: skip, or use the Shortcuts "Apple Watch Workout" trigger to post start/end if there's a Watch.

## 4. Charging at night as a sleep signal

- `sensor.battery_state` changes only reach HA when iOS lets the app run, so it can be minutes late (section 1).
- The Shortcuts "Charger" trigger (connected / disconnected) runs automatically with no confirmation (Apple automation page, section 2). Point it at "Run script" `script.phone_charging` / `script.phone_unplugged` in the HA app, which sets `input_boolean.phone_on_charge`. Keep `battery_state` as a backstop.
- Suggested `binary_sensor.likely_asleep` (template) needs 3 of these 4:
  - phone on charge
  - time between 22:30 and 06:00
  - room bulbs off, or night dim at its floor
  - camera label `lying`/`sleeping` for 10 minutes or more
- `binary_sensor.focus` turning on (Sleep Focus) and Wind Down begins are extra votes.
- "Unplugged after 05:00 plus a camera activity label" marks wake, which feeds F5.5.

## 5. Router integrations

| Router | HA support | What you get | Source |
| --- | --- | --- | --- |
| BT Smart Hub 1/2 (also Home Hub 6, Plusnet Hub Two reported) | Core, "legacy", YAML `device_tracker: platform: bt_smarthub` | Presence only | https://www.home-assistant.io/integrations/bt_smarthub/ |
| BT Home Hub 5 | Core, legacy | Presence only, setup errors reported | https://www.home-assistant.io/integrations/bt_home_hub_5 |
| Sky Hub | Core, UI | Presence per device, 30 s poll, trackers off until enabled | https://www.home-assistant.io/integrations/sky_hub/ |
| Virgin Media Hub 3 | Core, "Arris TG2492LG" | Presence | https://www.home-assistant.io/integrations/arris_tg2492lg |
| Virgin Media Hub 4/5 | No integration found | Use Ping/nmap | search, none found |
| TP-Link Deco | HACS only: amosyuen/ha-tplink-deco (maintenance mode), fork burrellka/ha-tplink-deco-kb, or AlexandrErohin/home-assistant-tplink-router | Presence, reboot | https://github.com/amosyuen/ha-tplink-deco |
| ASUS (ASUSWRT) | Core, UI | Presence, traffic, load, temps. No block switch | https://www.home-assistant.io/integrations/asuswrt/ |
| FRITZ!Box | Core, UI | Presence, connectivity sensor, per-device internet on/off switch, guest Wi-Fi switch and QR | https://www.home-assistant.io/integrations/fritz/ |
| Netgear | Core, UI | Presence, per-device "Allowed on Network" switch (needs Access Control on), internet status sensor | https://www.home-assistant.io/integrations/netgear/ |
| OpenWrt (luci/ubus), UniFi Network | Core | Presence. UniFi also has client block switches **(not checked here)** | |

**Router-agnostic fallback (recommended whatever the router)**
- **Ping** (core, UI). It gives a binary sensor with RTT and packet loss, plus an optional device tracker with `consider_home` (default 180 s), polling every 30 s. The docs warn that phones turn off Wi-Fi when idle, so put the tracker in the `person` entity next to the app's tracker. https://www.home-assistant.io/integrations/ping/
- **nmap tracker** (core). It scans a CIDR range, with a minimum gap between scans of known devices and an exclude list. The same phone caveat applies. https://www.home-assistant.io/integrations/nmap_tracker/ It needs the nmap binary and raw socket rights in the container **(unverified for the official HA image)**.
- Give each device a fixed IP with a DHCP reservation. On the iPhone, set the home network's Private Wi-Fi Address to "Fixed" rather than "Rotating", or MAC/IP-based tracking breaks **(iOS setting name unverified)**.

**Use cases that fit the plan**
1. **Second home/away signal.** `person` = app zone tracker + Ping on the phone (`consider_home` about 10 min). Away pauses nudges, turns lights off and stops camera Jev calls, which saves money.
2. **Guest or partner on Wi-Fi.** nmap or router trackers for known partner devices set `input_boolean.guest_mode`. That pauses the activity log, nudges and snapshot retention, and the lights fall back to plain presence. Unknown MAC detection is noisy with rotating private addresses, so use a known-device list only.
3. **Internet outage.** Ping `1.1.1.1` and `8.8.8.8`; both down for 2 minutes means outage. Push can't be sent while it's down, so log it and send "internet was down 14 min" once it's back. Show it on the dashboard.
4. **Camera or hub offline.** Ping the M1 IP. Down for 10 minutes makes a dashboard flag and one push. This also catches the camera's sleep/wake cycle, so use a long window.
5. **Blocking the M1's internet.** HA can only toggle it on FRITZ!Box or Netgear. On BT/Sky/Virgin, set it once in the router UI (parental controls or blocking by device) **(per-model UI unverified)**. An hourly check from the service ("can the camera reach the internet?") isn't possible from outside the camera, so just block it and check once.
6. **Bandwidth or router stats.** Only on ASUS/FRITZ/Netgear. Low value; skip.

## 6. Laptop health (System Monitor)

Source: https://www.home-assistant.io/integrations/systemmonitor/

- Sensors: processor use and temperature, load 1/5/15, fan speed, memory and swap, disk per mount point, network per interface, IP addresses, last boot, process binary sensors, pressure stall info, and **battery level, time left and a Charging binary sensor** on machines with a battery. Most are off by default.
- In a container: "the integration sees the system from inside that container", so disks, interfaces and processes can differ from the host, and other containers' processes usually can't be seen.
  - CPU, RAM, load and temperature come from kernel-wide `/proc` and `/sys`, so they should match the host **(unverified, standard psutil behaviour)**.
  - Disk: bind-mount the host filesystem read-only (for example `/:/host:ro`) and add `/host` as the disk sensor. That's community advice: https://community.home-assistant.io/t/system-sensor-not-reading-second-disk/389530
  - Network: `network_mode: host`. HA Container needs this anyway for WiZ discovery.
  - Processes: the Python service and Mosquitto run in other containers, so use Ping/HTTP checks or the Docker healthcheck for them, not process sensors.
- Alert ideas, each one push only and no repeats:
  - Laptop on battery (charging off) for 2 minutes: power cut or cable out. The laptop is a small UPS, so the alert can still go out if the router has power.
  - Battery below 20% while discharging: shut down cleanly.
  - Disk above 85%: probably snapshots or the HA recorder.
  - CPU temperature above 85 C for 10 minutes: lid closed, vents blocked, or a runaway Chromium.
  - RAM above 90% for 10 minutes: probably the kiosk.
  - Uptime reset (unexpected reboot): an info line on the dashboard.
  - Gateway `/mcp` health check failing: a RESTful binary sensor or a Python service heartbeat.
- Leave the HA `recorder` purge at its default 10 days, and exclude chatty sensors so the disk doesn't fill.

## 7. HA Assist chat with OpenRouter and the MCP gateway

- **OpenRouter integration** (core) works as a conversation agent and an AI Task. The model is picked per agent. AI tools options:
  - "Device control", which only touches exposed entities.
  - "Home Assistant (everything)", admins only, not satellites.
  - https://www.home-assistant.io/integrations/open_router/
- **MCP client integration** (core) connects to an MCP server over streamable HTTP, falling back to SSE.
  - Its tools become AI tools for any agent you allow in the agent's settings. The tool list refreshes every 30 minutes.
  - Tools only: no prompts, resources or sampling.
  - Auth: the docs only describe OAuth (client ID and secret). https://www.home-assistant.io/integrations/mcp/
  - Bearer token support isn't documented **(unverified)**. Options:
    - (a) The gateway serves a second, unauthenticated listener bound only to the internal compose network or localhost. HA uses host networking, so localhost works.
    - (b) Add FastMCP OAuth.
  - Don't hand the proxied HA tools back to HA: mount a "non-HA tools only" server for this, or tools will be doubled and could loop.
- **On the iPhone.** Typing in the app's Assist dialog is visible in the app but not stated in the docs **(unverified wording)**. Other entry points:
  - Control Center "Assist" control (iOS 18+); long-press to pick a pipeline.
  - Lock Screen and home screen Assist widget.
  - Shortcuts "Assist in app" (can start listening straight away).
  - Shortcuts "Assist prompt" (send text, get the reply back for the next step).
  - Sources: https://www.home-assistant.io/voice_control/apple, https://companion.home-assistant.io/docs/integrations/siri-shortcuts, https://www.home-assistant.io/blog/2024/09/16/getting-ready-for-ios18/
- **Voice in Assist** needs a speech-to-text engine in the pipeline. Without Nabu Casa, that means a Wyoming Whisper container (slow on an i5-4300U) or Groq Whisper via a custom integration. Whether the iOS app can use Apple's on-device speech recognition for Assist is **unverified**.
- **Cheaper F3.2b fallback.** A Shortcut does Dictate Text (Apple, free), then "Assist prompt" (OpenRouter agent with the MCP gateway tools), then Speak Text. That's the same flow as the planned custom POST endpoint, but there's nothing to build in the Python service, and it works on the LAN or over Tailscale.
- Costs follow the chosen OpenRouter model, the same as F3.2b's estimate.

## Open questions / unverified

- The iOS 26 Shortcut actions that read the sleep alarm and next Clock alarm (the newer community thread wasn't read).
- Whether Shortcuts Health actions run while the iPhone is locked.
- Does the user have an Apple Watch? Stand hours, sleep stages and better HRV depend on it.
- Which router the house has? That decides presence quality and whether the M1 block can be automated.
- Can HA's MCP client send a bearer header, or does it need OAuth or an internal no-auth listener?
- Does the iOS app's Assist use on-device speech recognition, or does it need a pipeline STT engine?
- Can nmap run in the official HA container without extra capabilities?
- Health Auto Export's current price.
