# HomeLab feature plan

Source: `rough-plan.md`, research notes in `docs/research/`, and the grilling session on 2026-12-30. Each feature has enough context to grill on separately.

## Goal

The bedroom/home office runs itself from what's already owned. Voice is how tasks get done. The screen shows what matters today. The camera watches habits. The lights follow presence and activity. Everything that can be connected is exposed as an MCP tool, so Claude can act on it like Claude Code acts on a repo, and new actions keep getting added.

## Settled decisions

- **Hub:** an old Ubuntu laptop (i5-4300U, 2 cores, 8 GB DDR3), always on with the lid closed, plugged into the monitor over HDMI. No Pi.
- **Stack:**
  - Home Assistant (HA) Container in Docker.
  - One Python service: FastMCP gateway, camera pipeline, scheduled jobs (APScheduler).
  - A Mosquitto container for ps5-mqtt.
  - Compose files must also run under podman on the Mac for development.
- **Orchestration:** no n8n or other workflow engine.
  - HA automations react to state.
  - The Python service runs scheduled and camera jobs.
  - Jev labels drive the camera workflows.
  - The LLM (Claude app, or HA's OpenRouter agent) handles spoken requests and picks tools itself.
- **Cost:** free and open-source software only. API spend stays under £2/month. Electricity isn't counted. No new hardware purchases.
- **Models:**
  - No local LLMs.
  - Small local non-LLM vision is allowed as a gate before Jev, using OpenCV frame differencing. MediaPipe Pose is allowed too but deferred.
  - Vision classification: TypeSafe AI Jev only, with no OpenRouter fallback.
  - Text LLM calls go through OpenRouter.
  - Claude Code jobs run through OpenRouter billing on the Claude Free plan.
- **Phone front end:** the Claude iOS app, Free plan, launched from its widget into voice mode. It has one custom connector, which is the gateway. Web search is built into the app.
  - The gateway is exposed through Tailscale Funnel on `/mcp` only, behind a bearer token.
  - Fallback if voice mode can't call custom connectors: an iOS Shortcut widget that does Dictate, then HA "Assist prompt", then Speak. HA's OpenRouter agent answers, so the Python service needs nothing extra.
- **Room voice:** deferred. Phone only for now.
- **Camera:** the existing Ou Nuo Fa M1 (FCC ID 2A296-M1, CY365 app). Accept its limits; don't buy a replacement.
- **Calendar:** the unofficial TimeTree exporter is fine despite the ToS and breakage risk. Move to TimeTree's official MCP when it ships (beta early 2027).
- **Email:** Gmail only. No Outlook, no Accenture data anywhere in the system.
- **Reminders:** HA Local To-do, not Apple Reminders.
- **Presence:** the camera handles room presence, not radar/mmWave, and SpaceSense stays out. The phone (zones, SSID) and Ping on a reserved IP handle home/away.
- **Extra inputs:** home/away, phone charging, Apple Health through the HA iOS app, router presence and laptop health all feed HA as sensors.
- **Router:** the ISP-managed Nokia G-240W-G. Change only static DHCP, Parental Control, IP Filter and DNS. Never touch WAN, GPON, VLAN, TR-069, firmware or factory reset.
- **Google TV:** the user debloats it with the cleanmytv repo. That's outside this plan.

## Phase 0: foundations

Grilled on 2026-12-30. Terms: see `GLOSSARY.md` (Hub, Service, Gateway). Decisions: `docs/adr/0001`, `docs/adr/0002`.

**Order:** F0.1 minimal (Ubuntu, Docker, Tailscale) → F0.2 spike on the Hub → rest of F0.1 → F0.3 → F0.4 → F0.5.

### F0.1 Hub setup

- **Goal:** an always-on Ubuntu Hub that runs the whole stack from one compose file and is managed entirely from the Mac.
- **Context:**
  - Fresh Ubuntu 26.04 LTS Desktop (minimal install). Desktop is needed later for the kiosk (F2.1). The only physical step: install Ubuntu and `openssh-server`, add the Mac's SSH key.
  - Everything else is one idempotent, shellchecked `hub/bootstrap.sh`, run over SSH from the Mac:
    - Docker Engine (not podman: HA wants host networking, privileged mode and ICMP).
    - Tailscale with Tailscale SSH and Funnel.
    - logind `HandleLidSwitch=ignore`.
    - Wi-Fi: the Hub is on Wi-Fi (no cable near). System-wide NetworkManager connection so it joins at boot without login, Wi-Fi power-save off.
    - Battery charge threshold (60–80%) if the model supports it.
    - Deploy timer (systemd, every 5 min): `git pull && bws run -- docker compose pull && bws run -- docker compose up -d`. The Hub needs no inbound access and GitHub holds no secrets.
    - Bitwarden Secrets Manager machine-account token in a root-only file.
    - Accurate clock (WiZ signing, F1.1).
  - SSH: key-only, password auth off, `ssh hub` alias on the Mac to the Hub's reserved LAN IP. From away: the Tailscale SSH Console in a browser. The Mac never joins the tailnet (ADR 0002).
  - Repo layout: root `compose.yaml`, `service/` (uv project), `ha/config/` bind-mounted into HA. HA YAML (configuration, automations, scripts, packages per feature) is tracked in git; `.storage/`, DB and logs are gitignored. HA reads secrets with `!env_var`.
  - Compose: HA Container (`network_mode: host`), Mosquitto, the Service. All third-party images pinned. `restart: unless-stopped` everywhere. Healthchecks on Mosquitto and the Service. The Service waits on Mosquitto healthy but not on HA. Bare `${VAR}` so a missing variable fails loudly. json-file log rotation (10 MB × 3).
  - Backups: HA YAML in git plus HA's built-in backup to a local dir. Offsite later (F4.3).
  - The laptop's make/model is unknown; the charge-threshold step is conditional.
  - Keyboard remapping (keyd) is optional.
- **Done when:** a reboot with the lid closed, and a router reboot, each bring back Wi-Fi, then every container, then HA answers on the LAN; `ssh hub` works from the Mac.
- **Research:** `hardware.md`, `orchestration-mcp-costs.md`.

### F0.2 Gateway spike: Claude app voice to custom connector

- **Goal:** settle the riskiest open question before building on it.
- **Context:**
  - Runs on the Hub, not the Mac (ADR 0002). Not throwaway: it is the first commit of the real Service (F0.3) with one `ping` tool.
  - Stateless streamable HTTP. Tailscale Funnel on port 443 serving path `/mcp` only (`tailscale funnel --https=443 --set-path=/mcp ...`).
  - Auth: FastMCP's built-in `StaticTokenVerifier`, two tokens mapped to `client_id` `app` (Claude app) and `cc` (Claude Code). The connector uses the Claude app's "API key" sign-in option (Bearer).
  - Free plan allows one custom connector. Anthropic's docs say connected tools work in voice mode but only name built-in connectors.
- **Done when:** saying "ping the house" in Claude app voice mode, started from the widget, calls the tool. If it can't, build the Shortcut fallback (F3.2b) next, before the rest of Phase 0, and record the decision.
- **Research:** `voice-frontend-and-orchestration.md`, `calendars-and-phone-voice.md`.

### F0.3 Service skeleton

- **Goal:** one Service that every later feature plugs into.
- **Context:**
  - From contributr (`contributr-fastmcp-patterns.md`):
    - `build_server(deps)` factory
    - typed Pydantic tools with `ToolAnnotations` presets
    - `mask_error_details`, `on_duplicate="error"`
    - CallLog middleware: one JSON line per call to stdout, including `client_id` from the access token
    - in-process `Client(server)` tests, `test_mode` in conftest, committed tool schema files (no fake services: real HA in `smoke-ha`)
    - Skip Entra OAuth and Redis.
  - Sub-servers are added when their feature lands, not stubbed. The skeleton has one `system` sub-server (`ping`) plus the HA proxy (F0.4). Own sub-servers are prefixed by domain (`reminders_add`); proxied HA tools stay unprefixed; collisions fail at startup.
  - Config: pydantic-settings `Settings` with `SecretStr` tokens; a missing token fails at startup (no defaults).
  - `/health` custom route for the compose healthcheck; private because Funnel only serves `/mcp`.
  - Dockerfile: `python:3.13-slim`, uv pinned (same version in Dockerfile, CI and hooks), `UV_COMPILE_BYTECODE=1`, `UV_LINK_MODE=copy`, cache mount, `uv sync --locked --no-dev`, non-root uid 10001. Allowlist `.dockerignore`.
  - Tooling:
    - ruff (contributr config, pinned exactly), pyright basic, pytest with `asyncio_mode=auto`.
    - `justfile`: `tidy`, `gate`, `smoke`, `deploy`. Gate = `ruff check`, `ruff format --check`, pyright, `uv lock --check`, pytest, gitleaks, `pip-audit` (non-blocking).
    - lefthook pre-commit: `ruff format` + `ruff check --fix` on staged files, gitleaks. Commits tidy, they don't verify.
    - Claude Code `SessionStart` hook: `uv sync`, `lefthook install`.
  - CI (GitHub Actions, public repo): `just gate`, then on `main` build and push amd64 image to GHCR with `GITHUB_TOKEN`, tagged `:main` and the commit sha. `concurrency` cancels in-progress runs except on main. Full-history gitleaks job.
  - Renovate: bumps pinned images, uv, ruff and Actions; automerge on green except the HA image (manual).
  - Public repo hygiene: secrets live in Bitwarden Secrets Manager; `.env.example` is committed and lists every key; GitHub secret-scanning push protection on; `.gitleaks.toml` extends defaults and allowlists `*.example`.
  - `AGENTS.md` is the single agent doc (what the project is, navigation, commands, what must pass); `CLAUDE.md` symlinks to it.
- **Done when:** unit tests pass natively (`uv run pytest`) on the Mac, a compose smoke test passes in podman (up, `/health` ok, `ping` over `/mcp`), CI pushes the image to GHCR, the Hub's timer picks it up, and each tool call writes one JSON log line with `client_id`.
- **Research:** `contributr-fastmcp-patterns.md`.

### F0.4 Everything-is-a-tool principle

- **Goal:** Claude can reach anything that's connected, and adding an action is cheap.
- **Context:**
  - The Gateway proxies HA's full `/api/mcp` (admin, ADR 0001) with `create_proxy` + `ProxyClient(StreamableHttpTransport(url, headers={"Authorization": "Bearer ..."}))` and `cache_ttl=0`, so a new HA script shows up on the next tool list.
  - Auth: try an HA long-lived token first (HA's docs only mention OAuth; one curl settles it). If rejected, use FastMCP's built-in client OAuth with a file token store. Least custom code either way.
  - New actions are either an HA script (no code) or a Python tool in a domain sub-server with a test and a committed schema file.
  - Claude Code runs on the Mac and reaches the Gateway through the public Funnel URL with the `cc` token (ADR 0002). Claude Code on the Hub arrives only with F3.5.
  - The Claude app's single connector is the whole system.
  - The add-a-tool steps live in `docs/agents/adding-tools.md`, linked from `AGENTS.md`.
- **Done when:** a new HA script shows up as a tool in the Claude app with no code change, and `docs/agents/adding-tools.md` exists.
- **Research:** `orchestration-mcp-costs.md`, `voice-frontend-and-orchestration.md`.

### F0.5 Router basics

- **Goal:** fixed addresses for the Hub and the phone.
- **Context:**
  - First log in as `userAdmin`. Back up the config and screenshot every page before changing anything. The ISP manages the router remotely (TR-069) and may overwrite changes.
  - Network > LAN: static DHCP entries (MAC to IP) for the Hub (needed for `ssh hub`) and the phone (Ping presence, F1.6).
  - The M1 camera's reservation and internet block move to F4.1: the camera probably needs internet for first pairing.
  - Which menus `userAdmin` can see is unknown until you log in.
- **Done when:** the Hub and phone keep the same IPs across reboots.
- **Research:** `nokia-router.md`.

## Phase 1: lights and devices

### F1.1 WiZ in HA with signing key

- **Goal:** reliable local control of the bulbs and the HDMI Sync Box.
- **Context:**
  - Newer WiZ firmware rejects unsigned `setPilot`. Test with a `getPilot` plus an unsigned `setPilot`.
  - If signing is needed, export `udp_signing_key` from the WiZ app ("export for local integration").
  - HA's key field (PR #199026) merged on 2026-12-30 and isn't released yet. Sync Box modes need pywizlight 0.6.7, which is likely in HA 2026.12.
  - The host clock must be accurate, because the bulbs reject signatures older than about 1 minute.
- **Done when:** every bulb and the Sync Box can be switched from HA, and Sync Box `effect: Cinematic` starts sync.
- **Research:** `wiz-and-presence.md`, `activity-lighting.md`.

### F1.2 Night slow dim

- **Goal:** lights dim from 23:00 to 02:00 while someone is in the room, and the user can turn it off.
- **Context:**
  - HA's WiZ integration ignores `transition`.
  - Every 5 minutes, work out the target brightness from the clock: 100% at 23:00 down to 10% at 02:00. A restart then lands back on the right level.
  - `input_boolean.night_dim` turns it off.
- **Done when:** the dim follows the curve, picks up correctly after an HA restart, and stops when turned off by voice or on the dashboard.
- **Research:** `activity-lighting.md`.

### F1.3 Manual override

- **Goal:** automations never fight the user.
- **Context:**
  - `input_boolean.auto_lights` and `timer.lights_override`.
  - Spot manual changes from state context: a user ID means a change from the HA app; no parent and no user means the WiZ app, the remote or the bulb.
  - Ignore changes within 10 s of the system's own commands, because HA only keeps a command's context for about 5 s.
- **Done when:** a manual change pauses automatic lights for the override period, and they resume afterwards.
- **Research:** `activity-lighting.md`.

### F1.4 Google TV control

- **Goal:** the TV is a tool: power, keys, open an app.
- **Context:**
  - Use HA's `androidtv_remote` integration (Remote protocol v2, no ADB).
  - It can't report playback state, and commands don't work inside Netflix.
- **Done when:** the TV turns on and off and opens apps through the gateway.
- **Research:** `hardware.md`.

### F1.5 PS5 and gaming signals

- **Goal:** know reliably when a game is being played.
- **Context:**
  - ps5-mqtt gives local awake/standby. It needs Mosquitto and Remote Play turned on.
  - HA's PlayStation Network integration gives the "now playing" name. It polls the cloud every 30 s, and its token expires every 2 months.
  - Sync Box scene state is the fastest signal.
- **Done when:** HA has a `binary_sensor.gaming` that follows PS5 state within about 1 minute.
- **Research:** `activity-lighting.md`, `hardware.md`.

## Phase 1b: context inputs

These are extra signals for rules, nudges, the sleep log and the briefing. Each one is an HA entity, so the gateway exposes it as a tool automatically.

### F1.6 Home/away

- **Goal:** know whether the user is home, and act when that changes.
- **Context:**
  - Inputs:
    - HA iOS app zone (GPS)
    - SSID/BSSID sensors
    - the Ping integration on the phone's reserved IP (F0.5)
  - Combine them into one `binary_sensor.home`. Phone sensors can lag because iOS decides when background updates run. Shortcuts "arrive"/"leave" automations are the fast path.
  - Leaving: lights, TV and the Sync Box go off, and nudges and camera logging pause.
  - Arriving: auto lights resume (respecting F1.3 and F1.2), and the dashboard wakes.
  - Ping only sees an asleep phone intermittently, so treat it as a supporting signal, never the only one.
- **Done when:** leaving turns everything off within about 2 minutes, and coming back restores it.
- **Research:** `ha-inputs-health-router.md`, `nokia-router.md`.

### F1.7 Sunrise before the alarm

- **Goal:** WiZ fades up over the 30 minutes before the iPhone alarm.
- **Context:**
  - iOS has no `next_alarm` sensor; it's Android-only.
  - A Shortcut reads the next alarm or sleep alarm and writes it to `input_datetime.next_alarm`. It runs on three triggers that all work without confirmation: Clock app closed, Wind Down begins, and daily at 22:00.
  - HA steps the brightness up every 5 minutes from T-30, because WiZ ignores `transition`.
  - "Alarm goes off" / "Waking Up" turns the lights full on as a safety net.
  - Shortcuts has known community-reported gaps reading alarms, so a wake-time helper you set by voice or on the dashboard is the fallback.
  - Respects the manual override (F1.3).
- **Done when:** the fade starts 30 minutes before a set alarm on 5 mornings in a row.
- **Research:** `ha-inputs-health-router.md`, `activity-lighting.md`.

### F1.8 Likely-asleep sensor

- **Goal:** a solid "asleep" signal without relying only on the M1's poor camera.
- **Context:**
  - Inputs:
    - the Shortcuts "Charger connected" trigger, which is instant, calls an HA script and needs no confirmation
    - `battery_state` from the HA app
    - the time window
    - the room being dark
    - the camera label (lying or sleeping)
    - Sleep Focus
  - `binary_sensor.likely_asleep` turns on when 3 of the 4 main inputs agree (charging, time window, dark, camera label).
  - It feeds the sleep log (F5.5), turns off the night dim (F1.2) and suppresses nudges.
- **Done when:** the sensor matches actual bed times on most nights in a week.
- **Research:** `ha-inputs-health-router.md`.

### F1.9 Apple Health inputs

- **Goal:** phone activity data as HA sensors, free.
- **Context:**
  - No Apple Watch, so only phone data is available: the HA iOS app's Labs Health steps sensor (app 2026.8+) plus the pedometer's distance, floors and activity type.
  - Heart rate, heart rate variability, sleep stages, exercise minutes and stand hours all need a Watch, so they're out.
  - Uses:
    - a "barely moved today" nudge, folded into F5.2
    - steps and floors in the briefing (F3.4) when asked
    - a step trend on the dashboard
- **Done when:** the chosen Health sensors update in HA without opening the app.
- **Research:** `ha-inputs-health-router.md`.

### F1.10 Network presence and outages

- **Goal:** use the router and network as inputs.
- **Context:**
  - The Nokia G-240W-G has no HA integration. Optionally, a small poller in the Python service reads the client list. bsiamer/gpon-godmode shows how, for the sibling G-240W-F: an RSA+AES encrypted login to `/login.cgi`, then devices from `/macfilter.cgi`. It's unverified on G-240W-G, and a polling session might lock out other logins.
  - The Ping integration is the router-agnostic default for presence and for checking devices are up.
  - Uses:
    - **Guest mode:** when a phone from a list of known partner or friend devices appears, pause camera logging and nudges.
    - **Internet outage log:** ping a public host; the push goes out once the connection is back.
    - **Offline alerts:** a push if the M1 or the Sync Box drops off the network.
- **Done when:** guest mode turns on from a known device, and an outage and a camera dropout each produce one alert.
- **Research:** `nokia-router.md`, `ha-inputs-health-router.md`.

### F1.11 Laptop health

- **Goal:** the hub tells you before it breaks.
- **Context:**
  - The System Monitor integration gives CPU, RAM, disk, temperature, uptime, and the laptop battery with a charging sensor.
  - In the container, disk needs a read-only bind mount, and HA runs with `network_mode: host`.
  - Alerts:
    - disk over 85%
    - temperature high for 10 minutes
    - RAM over 90%
    - battery discharging, which means a power cut, so push while there's still battery left
  - Also exposed as tools, so "how's the server?" works by voice.
- **Done when:** each alert fires once when its condition is forced.
- **Research:** `ha-inputs-health-router.md`.

## Phase 2: dashboard

### F2.1 Kiosk screen

- **Goal:** the monitor shows today at a glance.
- **Context:**
  - Ubuntu auto-logs in and opens Chromium full screen (`--kiosk`) on an HA dashboard.
  - Keep the page static or lightly animated, because the Haswell graphics are old.
  - Screen off when nobody is in the room is a nice-to-have, using DPMS or `wlr-randr` driven by presence.
- **Done when:** after boot, the dashboard is on screen with no login and no window decorations.
- **Research:** `hardware.md`.

### F2.2 Calendars

- **Goal:** the shared TimeTree calendar and the personal calendars on one view.
- **Context:**
  - TimeTree-Exporter runs on a schedule (every 15 minutes) and writes an `.ics` file that HA's Remote Calendar reads. It logs in with email and password or a browser cookie, and could break without warning.
  - iCloud through CalDAV with an app-specific password. Support for recurring events is partial.
  - Google Calendar through its secret iCal address.
- **Done when:** today's events from all sources show on the dashboard, and the dashboard flags when a source goes stale.
- **Research:** `calendars-and-phone-voice.md`, `email-and-outlook.md`.

### F2.3 Weather and headlines

- **Goal:** weather plus one top general headline and one top tech headline.
- **Context:**
  - Weather from Open-Meteo, which is free and includes the Met Office UK 2 km model.
  - Headlines through HA's Feedreader: the BBC News RSS feed and the Hacker News top story (hnrss.org).
  - All config, no code.
- **Done when:** the three tiles update on their own.

### F2.4 Reminders tile

- **Goal:** open reminders visible on the screen.
- **Context:** HA Local To-do list with due times.
- **Done when:** a reminder added by voice appears within seconds.

## Phase 3: voice and agent

### F3.1 Core gateway tools

- **Goal:** the tools that make voice useful.
- **Context:**
  - The proxied HA tools (F0.4).
  - Reminders: add, list and complete.
  - `clear_nudge` ("done physio", "washing's away").
  - Activity log queries ("how long have I been at my desk?").
  - Read-only tools carry `read_only_hint`. No shell and no file writes.
- **Done when:** each tool works from the Claude app and has an in-process test.

### F3.2 Phone voice trigger

- **Goal:** one tap from the iPhone 15 home screen to talking to the system.
- **Context:**
  - (a) The Claude app widget opens voice mode, which uses the gateway connector.
  - (b) Fallback, only if F0.2 fails: a Shortcut widget that does Dictate, then HA "Assist prompt", then Speak, over Tailscale. HA's OpenRouter agent answers using its tools (F3.6). That costs about £0.10/month on Haiku.
  - The iPhone 15 has no Action button.
- **Done when:** tap, speak and get a spoken answer in under about 7 s.
- **Research:** `calendars-and-phone-voice.md`, `voice-frontend-and-orchestration.md`.

### F3.3 Voice reminders

- **Goal:** "remind me to X at Y" works and fires on time.
- **Context:** the LLM pulls out X and Y and calls the reminder tool. One HA automation sends a push to the HA companion app (free, 500 a day) when an item falls due.
- **Done when:** a reminder set by voice arrives on time as a push.

### F3.4 On-request briefing

- **Goal:** "what should I know?" gives one spoken answer.
- **Context:**
  - Covers today's calendar, important emails (F6.1), open nudges and the weather.
  - It runs only when asked and is never pushed.
- **Done when:** one voice request returns all four sections in a short answer.

### F3.5 Agent tasks

- **Goal:** hand heavier work to Claude Code by voice.
- **Context:**
  - The `run_agent_task` tool queues a headless `claude -p` run on the laptop, with OpenRouter as the backend: `ANTHROPIC_BASE_URL=https://openrouter.ai/api`, `ANTHROPIC_AUTH_TOKEN` set to the OpenRouter key, and `ANTHROPIC_API_KEY=""`.
  - Tools are limited to WebSearch, WebFetch and Read. The task has a daily spend cap, and the result goes to the phone as a push.
  - Never run Claude Code for each voice command, because it costs about 8 times a direct agent call.
- **Done when:** a spoken research request returns a pushed summary, and the cap stops runaway spend.
- **Research:** `orchestration-mcp-costs.md`, `voice-frontend-and-orchestration.md`.

### F3.6 Assist chat

- **Goal:** type or talk to the house from the HA app, with the same tools as the Claude app.
- **Context:**
  - HA's OpenRouter integration is the Assist conversation agent. Turn on "Prefer handling commands locally" so device commands skip the LLM.
  - HA's MCP client integration gives Assist the gateway's custom (non-HA) tools. Only expose those, or the HA tools get doubled.
  - HA's MCP client docs only mention OAuth, so the gateway probably needs a second listener without auth that only HA can reach on the laptop. That's unverified.
  - The iPhone can open Assist from Control Center, a widget or Shortcuts. The same agent also backs the F3.2b fallback and later room voice.
  - Whether in-app Assist voice needs a speech-to-text engine is open. Groq Whisper is the cheap option.
- **Done when:** a typed "add a reminder" and a typed "turn off the lights" both work from the HA app.
- **Research:** `ha-inputs-health-router.md`, `echo-dot3-flash.md`.

## Phase 4: camera and activity

### F4.1 M1 camera local stream

- **Goal:** frames from the existing camera, with no cloud involved.
- **Context:**
  - The camera is an Ou Nuo Fa M1 with the CY365 app. Its setup hotspot starts with `EEE` or `FFF`.
  - The reverse-engineered clients for this firmware are 26medias CY365 (Node) and RomuaIdo/cy365-local-camera (Python, standard library only). A patched aiopppp may also work, with discovery key `3c c4 68 0a`; that's untested.
  - Expect 640x480 MJPEG at a low frame rate, waking about every 30 s. Keep it powered over micro USB.
  - After first pairing: static DHCP entry for the M1 (moved from F0.5), then block its internet on the router (Parental Control by MAC, or IP Filter "Drop for upstream"; not MAC Filter), because the servers it calls are hardcoded IPs and the protocol's security is weak.
  - Confidence is medium-high for an `EEE` camera and low for `FFF`.
  - Mount it where it sees the bed, the desk, the floor space and the drying rack.
- **Done when:** the service saves a frame on demand with the camera's internet blocked. Run the 30-minute test plan in `camera-fcc-and-nosolder-voice.md` first.
- **Research:** `alibaba-mini-cam.md`, `camera-fcc-and-nosolder-voice.md`.

### F4.2 Activity classifier

- **Goal:** one current room activity: gaming, chilling, desk-work, lying, sleeping, floor, or absent.
- **Context:**
  - OpenCV frame differencing decides whether a frame is worth sending. Only changed frames go to Jev.
  - Jev answers typed questions (pick one of the labels, yes/no for "person present") with probabilities.
  - Combine with the other signals: `binary_sensor.gaming`, TV state and the time of day.
  - A new label must hold for 2 minutes before it changes `input_select.room_activity`.
  - The first task is one Jev call that reads `usage.input_tokens`, to measure tokens per image. Jev image input is experimental and needs an opt-in header.
- **Done when:** the label follows reality across a test day, and the cost per day has been measured.
- **Research:** `camera-and-vision.md`, `activity-lighting.md`.

### F4.3 Activity log and storage

- **Goal:** a record of where the time goes, without keeping footage.
- **Context:**
  - Store each label change in SQLite with its timestamp, label and confidence.
  - Keep low-res snapshots for 24 hours only, for tuning.
  - Cheap video options: short clips around events and a daily timelapse at one frame a minute, a few MB a day. Optional, given the camera's frame rate.
- **Done when:** log queries ("time at the desk today") answer from SQLite, and the service deletes snapshots older than 24 hours.

## Phase 5: behaviour automations

### F5.1 Activity-driven lighting

- **Goal:** the lights match what's happening in the room.
- **Context:**
  - Gaming turns the room bulbs off and starts Sync Box Cinematic (scene 201). Leave gaming only after the PS5 has been off for 5 minutes.
  - Chilling rotates a random relax-type scene every 15 minutes.
  - Lights go off after 30 minutes with no person detected.
  - Respects the override (F1.3) and the night dim (F1.2).
- **Done when:** each activity produces its lighting and a manual change wins.
- **Research:** `activity-lighting.md`.

### F5.2 Nudges

- **Goal:** gentle prompts for unhealthy patterns, with exactly one alert each.
- **Context:**
  - Lying down for more than 1h30, except in the run-up to bed.
  - Desk work for more than 2 hours.
  - In the room for more than 4 hours.
  - Barely moved today, from steps (F1.9).
  - Paused while away (F1.6), in guest mode (F1.10) or likely asleep (F1.8).
  - Each nudge is one subtle light shift if you're in the room, or one push if you're not. No escalation, no repeats.
  - Saying "done" clears it (`clear_nudge`).
- **Done when:** each rule fires once at its threshold and clears by voice.

### F5.3 Physio check

- **Goal:** know whether physio happened today.
- **Context:**
  - The camera's "floor" label counts as a session, or the user says "done physio".
  - Rep counting (MediaPipe) is deferred, and the M1's frame rate probably rules it out anyway.
- **Done when:** the day shows physio done or not done, and one nudge fires if it isn't done by a set time.

### F5.4 Washing

- **Goal:** washing doesn't sit on the rack, and washing gets done.
- **Context:**
  - Hourly snapshot while the room is lit, cropped to the rack, skipped when nothing has changed, then Jev answers yes/no: "clothes on rack?".
  - Track when washing was first seen.
  - Nudge if washing has been on the rack more than 3 days, or if no washing has been seen in 2 weeks.
  - Night IR images are greyscale but still usable.
- **Done when:** both nudges fire correctly, and "washing's away" clears the first.

### F5.5 Sleep log

- **Goal:** bed and wake times, from labels the system already has.
- **Context:**
  - Sleep start comes from `binary_sensor.likely_asleep` (F1.8). Sleep end is the first stretch of activity in the morning, or the alarm (F1.7).
  - Store it in SQLite.
- **Done when:** a weekly trend shows on the dashboard.

### F5.6 Today tile

- **Goal:** time so far today by activity, compared with the limits.
- **Context:** an HA dashboard card fed from the activity log (F4.3).
- **Done when:** the tile shows hours by label, with the nudge thresholds marked.

## Phase 6: email

### F6.1 Gmail triage

- **Goal:** show only the emails that matter.
- **Context:**
  - HA's built-in IMAP integration with an app password (needs 2-Step Verification). It fires an event for each new mail, with sender, subject and the start of the body.
  - Drop promotions and newsletters with rules, without an LLM.
  - One Jev pick-one call labels each email important, later or ignore.
  - Store only the label and a one-line summary.
  - Important emails show on a dashboard tile and in the briefing (F3.4).
  - Cost is about $0.06/month at 100 emails a day.
- **Done when:** important mail appears on the dashboard within 15 minutes and nothing else does.
- **Research:** `email-and-outlook.md`.

## Later and optional

- **Room voice:** the old Echo is a Dot 3rd gen (D9N29T). The options are:
  - The stock firmware plus a dev-mode custom skill ("Alexa, ask house to...") and HA "Alexa Devices" replies. Free, but Amazon hears everything and setup updates the firmware.
  - Flashing with echo-dot-assist. It needs soldering to 3 pads inside the case.
  - A used Dot 2nd gen, which flashes with no soldering. That's a purchase.
  - With any of them: Groq Whisper for speech-to-text (about $0.10/month) and Google Chirp 3 HD for text-to-speech (free tier).
  - Research: `alexa-repurpose.md`, `echo-dot3-flash.md`, `camera-fcc-and-nosolder-voice.md`.
- **Jev request triage:** an experiment where Jev sends spoken requests to a cheap model, Claude Code or vision. Only useful on the Shortcut or Echo path; the Claude app routes for free.
- **Jev long-term memory:** use Jev classification to decide what gets remembered.
- **TimeTree official MCP:** swap out the exporter when it ships.
- **Screen off when the room is empty.**
- **MediaPipe rep counting:** if the camera ever changes.

## Cost estimate (monthly, API only)

| Item | Estimate |
| --- | --- |
| Jev camera labels (gated, every few minutes at most) | about $0.10 to $0.50 |
| Jev rack checks and email triage | about $0.10 |
| Claude app voice and web search | £0 (Free plan) |
| OpenRouter: Claude Code agent tasks, Shortcut fallback | about £0.10 to £0.50 |
| Weather, headlines, calendars, push, Tailscale | £0 |
| Total | about £0.25 to £1.00 |

OpenRouter top-ups carry a 5.5% fee with a $0.80 minimum, so top up in larger amounts and less often.

## Open questions

- Can Claude voice mode call a custom connector? F0.2 settles it.
- Do the bulbs need the signing key, and which HA release ships the key field?
- Is the M1's hotspot `EEE` or `FFF`, and does the local client connect?
- How many tokens does Jev use per image, and how accurate is it on indoor activity?
- Can FastMCP proxy HA's MCP server with a long-lived token, or does it need OAuth?
- Where can the camera go so it sees the bed, the desk, the floor and the rack?
- Does the HA Sync Box entity list the sync modes?
- What can `userAdmin` see on the Nokia, and does the ISP revert LAN-side changes?
- Does the gpon-godmode login work on G-240W-G firmware?
- Can HA's MCP client send a bearer token, or does the gateway need a second listener without auth?
- What make/model is the laptop (charge threshold support)? It is on Wi-Fi, not wired.
