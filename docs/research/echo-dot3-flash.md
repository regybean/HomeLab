# Flashing the Echo Dot 3 (D9N29T) as a voice satellite

Researched 2026-12-30. Builds on [alexa-repurpose.md](alexa-repurpose.md); does not repeat it.

## Summary

1. **Use echo-dot-assist, not EchoMuse, for this Dot.** Both support D9N29T (codename `donut`). echo-dot-assist keeps Amazon's mic processing and wake word engine ("Alexa", best pickup), has 4.6k stars, daily commits and an active issue tracker with donut reports. EchoMuse replaces all of Amazon's userspace with its own Linux and runs openWakeWord on the Echo ("Hey Jarvis" etc.); cleaner, but its Dot 3 support is newer.
2. **Hardware job:** open the case, solder three wires from a cut USB-A cable to test pads TM3 (GND), TM4 (D-), TM5 (D+). Leave red (5 V) unconnected. Fine-pitch soldering, moderate. Tools about £25-45 if you own nothing. Plan one evening (3-5 hours first time).
3. **Old firmware: neutral to slightly helpful. Keep it offline.** The donut unlock (kamakiri-donut) is a MediaTek bootrom exploit, and every donut build has anti-rollback version 1, so firmware age should not block it (inference from firebreak's build table). The unlock reflashes Fire OS 6574.1 anyway. All projects still say: never set it up in the Alexa app, never put it on Wi-Fi before the lockdown step.
4. **Brick risk is real but mostly recoverable.** The bootrom is in silicon, so a failed run can usually be retried. Known dead ends: a worn eMMC that refuses writes (#112) and one open "dark ring after kamakiri v1.1.0" case (#298).
5. **What it runs:** `hassmic` daemon, seen by HA as an ESPHome device (native API, port 26053). Wake word on the Echo (Amazon engine default; microWakeWord built in but "much worse"; or openWakeWord in HA). LED ring, four buttons, hardware mute, speaker, 3.5 mm out, timers, `assist_satellite.announce` TTS all work.
6. **HA not strictly required.** ESPHome mode needs an ESPHome API client (HA in practice). Wyoming mode (`PROTO=wyoming`, port 16700) talks plain Wyoming, which a custom Python server could serve; you lose timers, announcements, entities, arbitration. The README itself mentions a non-HA realtime agent using Wyoming mode.
7. **Free STT/TTS without Nabu Casa or local models:** STT = Groq Whisper via HACS `ha-openai-whisper-stt-api` (free tier; paid is $0.04/audio hour, 10 s minimum per request, so ~$0.10/month at 30 requests/day). TTS = Google Translate TTS (core, free, unofficial), Edge TTS (HACS, free, unofficial), or Google Cloud TTS (official, 1M Chirp 3 HD chars/month free, streams, needs billing enabled).
8. **Conversation agent:** core OpenRouter integration (since 2025.8) is a conversation agent with "AI tools". HA's MCP client integration (since 2025.2) adds an external MCP server's tools (Streamable HTTP or SSE, not stdio) as another AI tools set; selecting it for the OpenRouter agent is very likely but not stated on the OpenRouter page. Turn on "Prefer handling commands locally" so light/timer commands skip the LLM.
9. **Latency (estimate):** after you stop talking, ~1.5-2.5 s for a local-intent device command, ~2.5-5 s for an LLM answer, ~4-7 s if the LLM calls a tool.

## 1. Flashing procedure

### Which project

| | echo-dot-assist | EchoMuse |
|---|---|---|
| Repo | [Gamer92000/echo-dot-assist](https://github.com/Gamer92000/echo-dot-assist) (MIT, 4.6k stars, pushed 2026-12-30) | [wilbowes/EchoMuse](https://github.com/wilbowes/EchoMuse) (MIT, 1.8k stars, pushed 2026-12-30) |
| Donut status | Tested ("tried on one Echo of each model"), many donut users in issues | Supported; board profile read from one unit ([boards.md](https://github.com/wilbowes/EchoMuse/blob/main/docs/boards.md)) |
| Amazon code at runtime | Keeps Amazon's mixer, AFE and Pryon wake engine; firewalls them to LAN only | None of Amazon's userspace (own "emOS"); keeps kernel and a few libs |
| Wake word | Amazon "Alexa" (plus Echo/Computer downloadable), microWakeWord, or HA openWakeWord | openWakeWord on the Echo: Hey Jarvis, Alexa, Hey Mycroft, Hey Rhasspy, or train your own |
| Unlock | By hand per XDA thread (author's request) | Uses [firebreak](https://github.com/bboe/firebreak) (`uvx firebreak@latest unlock`) |
| Setup PC | Linux on bare metal (live USB fine) | Chrome/Edge (WebUSB) plus a controller container |
| Caveat | "Vibecoded, unaudited, your risk" | "young and actively developed" |

Both depend on R0rt1z2's [kamakiri-donut](https://xdaforums.com/t/unlock-root-twrp-unbrick-amazon-echo-dot-3rd-gen-2018-donut.4801400/) bootrom exploit, TWRP and `boot-root`. The XDA thread returned 403 to automated fetch, so its exact steps are not quoted here.

### Pads and wiring

From the [donut device page](https://github.com/Gamer92000/echo-dot-assist/blob/main/devices/donut/README.md):

| USB wire | Pad |
|---|---|
| black (GND) | TM3, or any ground (metal shield works) |
| white (D-) | TM4 |
| green (D+) | TM5 |
| red (5 V) | nothing; insulate it |

- The Echo is powered by its own 12 V adapter, not USB.
- Use a USB-A plug at the PC end. A cut USB-C cable needs a 5.1 kOhm resistor from CC to ground or the PC sees nothing.
- Solderless options: 3D-printed pogo-pin holders ([Printables](https://www.printables.com/model/1904685-echo-dot-3-donut-pogo-pin-holder-for-tm3-tm4-tm5-s), [MakerWorld](https://makerworld.com/cs/models/3551062-echo-dot-3-usb-jig), [EchoMuse-linked dock](https://makerworld.com/models/3394784)). The page warns pressed contacts can drop mid-unlock; reseat and rerun.
- Weak wires show up later: kamakiri runs at USB full speed, but fastboot runs at high speed, so bad joints pass the exploit then fail fastboot with `error -71` ([#95](https://github.com/Gamer92000/echo-dot-assist/issues/95), resolved as "bad USB connection"). Short, tidy wires matter.
- How to open the case: linked from the XDA thread's requirements (not read).

### Tools to buy (UK, approximate, unverified prices)

| Item | Approx. price |
|---|---|
| Fine-tip temperature-controlled iron (Pinecil, or a basic 60 W kit) | £15-35 |
| 0.5-0.6 mm leaded solder, flux pen | £5-8 |
| Sacrificial USB-A cable | £2 |
| Plastic pry tools / spudger, Kapton tape | £5 |
| Multimeter (continuity check of the joints) | £10, optional |

Skip the iron entirely if you can borrow a 3D printer for a pogo jig (pogo pins about £5).

### Firmware age and staying offline

- donut builds 1895 to 8888 all carry anti-rollback 0x0001 for preloader, TEE and LK ([firebreak devices.md](https://github.com/bboe/firebreak/blob/main/docs/devices.md#donut)). kamakiri is a bootrom exploit (in the SoC, not patchable by OTA). So a 4-year-old build should unlock as well as any; this is inference, not a stated guarantee.
- The echo-dot-assist page pins Fire OS 6574.1 (NS65741) and flashes it into both A/B slots during step 1, whatever the Echo ran before. Users report 6575.1 (build 13759592580) also works with a small patch ([#475](https://github.com/Gamer92000/echo-dot-assist/issues/475)).
- Generic advice from echo-dot-assist and firebreak: "Never let the Echo update: do not set it up with the Alexa app, and keep it off Wi-Fi until the install puts it there."

### Brick risk and recovery

- "The install unlocks the bootloader and writes the system partition: it can brick the Echo" ([README](https://github.com/Gamer92000/echo-dot-assist#readme)).
- Bootrom stays reachable after a failed run, so retry is normal ([donut page](https://github.com/Gamer92000/echo-dot-assist/blob/main/devices/donut/README.md#usb-access)). firebreak has a `short` command for an Echo that shows no light, and a `backup` command that dumps every eMMC partition ([firebreak README](https://github.com/bboe/firebreak)).
- Back to stock: reflash stock firmware from TWRP, or `firebreak stock` (Fire OS 8888, erases and relocks).
- Donut failure reports:
  - [#112](https://github.com/Gamer92000/echo-dot-assist/issues/112): fastboot stays locked; `expdb` refuses writes; likely failing eMMC on an already-dead unit. A second, healthy unit hit the same symptom (comment).
  - [#298](https://github.com/Gamer92000/echo-dot-assist/issues/298) (open): kamakiri v1.1.0 finished, ring stays dark, only bootrom visible.
- Risk feel: low-moderate. Worst case is a £0 device you were not using.

### Step list

1. Check the base says D9N29T (not C78MP8 or 36EBT3). Do not power it on Wi-Fi.
2. On the Ubuntu laptop (bare metal, not a VM): `git clone` echo-dot-assist, install `adb fastboot python3 make unzip e2fsprogs`, copy `scripts/51-echo-unlock.rules` to `/etc/udev/rules.d/`.
3. Read the XDA donut thread in full. Download its kamakiri-donut and boot-root files.
4. Open the Dot, solder TM3/TM4/TM5 to a USB-A cable (or fit a pogo jig). Check continuity.
5. Run `scripts/setup.sh donut`. It downloads stock 6574.1 from FTVDB and verifies the sha256.
6. When it says so, run the kamakiri unlock by hand per the thread. Stop at TWRP (white ring).
7. Flash 6574.1 into both slots as the page lists (TWRP swaps slot itself; do not run `bcbtool set_active`).
8. Install boot-root by hand from TWRP until `adb shell id -u` prints 0.
9. Let setup take the CI prebuilt (`PREBUILT=1`) or build; `scripts/probe.sh` must report no different libraries.
10. Lockdown (`lockdown.sh`) before Wi-Fi, then `wifi-join.sh`. Do not reboot between these.
11. `scripts/install-system.sh`. Back up `secrets/update.key`. Desolder wires.
12. In HA: ESPHome device appears (or add `<ip>:26053`), pick the Assist pipeline, say "Alexa".
13. Give the Echo a DHCP reservation; optionally block its internet at the router as well.

## 2. What the result runs

From the [README](https://github.com/Gamer92000/echo-dot-assist#readme), [donut page](https://github.com/Gamer92000/echo-dot-assist/blob/main/devices/donut/README.md), [Wake words](https://github.com/Gamer92000/echo-dot-assist/blob/main/docs/wiki/Wake-words.md), [Advanced](https://github.com/Gamer92000/echo-dot-assist/blob/main/docs/wiki/Advanced.md):

- **Wake word:** three engines.
  - Amazon Pryon on the Echo (default, "hears best", supports "Alexa, stop", best multi-Echo arbitration). "Alexa" ships; "Echo", "Computer", "Amazon", "Ziggy" need a one-time download via a registered session (the settings page guides it, with an OTA guard).
  - microWakeWord on the Echo: "deprecated", "much worse".
  - Home Assistant openWakeWord: Echo streams mic to HA all the time (~256 kbit/s).
- **Protocol:** ESPHome native API (default; hassmic reimplements the protocol, no ESPHome code; API 1.19) or Wyoming (`PROTO=wyoming`, port 16700, plain TCP).
- **Hardware support:** LED ring (custom animations, HA light entity), action/volume buttons as HA events, hardware mute latch, speaker (TAS2770, optional +2 dB gain), 3.5 mm out, Bluetooth (A2DP sink, BT proxy, HFP calls), Music Assistant via Sendspin.
- **Audio quality:** stock Amazon front end, so far-field pickup and barge-in over music as stock. Speaker is the Dot 3's small driver; same as stock. Unverified subjectively.
- **TTS announce:** yes, via `assist_satellite.announce` and media player. Open bug: announce sometimes never reports finished ([#383](https://github.com/Gamer92000/echo-dot-assist/issues/383)).
- **Needs HA?** HA 2026.8+ for ESPHome mode (encryption key, clock). Wyoming mode is a generic protocol: a custom server using the Python `wyoming` package should work for voice, wake, buttons, ring; no timers/announcements/entities. The README mentions a realtime agent ("hermes-talk") using it. Custom server path is unverified in practice.
- **Donut-specific open issues:**
  - Reboot every ~35 h from an Amazon service memory leak under lockdown; workaround is stopping `neo-coordinator neo-init` ([#454](https://github.com/Gamer92000/echo-dot-assist/issues/454)), fix reported in progress.
  - Jack detector stuck on "plugged in" mutes the speaker on some units ([#472](https://github.com/Gamer92000/echo-dot-assist/issues/472), [#473](https://github.com/Gamer92000/echo-dot-assist/issues/473)).
  - With HA 2026.12 voice arbitration plus other satellites, the Echo always loses ([#393](https://github.com/Gamer92000/echo-dot-assist/issues/393)). Irrelevant with one satellite.

EchoMuse equivalents: ESPHome satellite via its controller (HA app or Docker), openWakeWord on-device, ring/buttons/mic/speaker all supported, "Run without Home Assistant" listed as a non-goal ([README](https://github.com/wilbowes/EchoMuse#readme)). A donut on-device wake word "Not installed" bug was fixed ([#1355](https://github.com/wilbowes/EchoMuse/issues/1355)).

## 3. STT and TTS without Nabu Casa or local models

### STT

| Option | Type | Cost | Notes |
|---|---|---|---|
| Groq Whisper via [ha-openai-whisper-stt-api](https://github.com/fabio-garavini/ha-openai-whisper-stt-api) (HACS, pushed 2026-12-16) | Cloud | Free tier; paid $0.04/h turbo, $0.111/h large-v3, 10 s minimum per request ([Groq docs](https://console.groq.com/docs/speech-to-text)) | Also does OpenAI, Mistral (Voxtral), Cohere, custom OpenAI-compatible URL. README says Groq free up to 28,800 audio s/day; Groq's [rate limits page](https://console.groq.com/docs/rate-limits) lists 100 requests/day, 7,200 s/day for Whisper on the base plan. Either is enough for home use. |
| Mistral Voxtral (same integration) | Cloud | README says free up to 1B tokens/month (unverified) | Backup provider |
| Core OpenAI integration STT | Cloud | Paid | Official endpoint only, no base URL change ([docs](https://www.home-assistant.io/integrations/openai_conversation/)) |
| Google Cloud STT ([core](https://www.home-assistant.io/integrations/google_cloud/)) | Cloud | 60 min/month free (from memory, unverified) | Needs billing account |
| OpenRouter audio input | Cloud | Per-token | No HA STT integration found; would need custom code. Unverified. |

Cost at 30 requests/day on paid Groq turbo: 30 x 10 s x 30 days = 2.5 h = $0.10/month.

### TTS

| Option | Type | Cost | Streaming | Notes |
|---|---|---|---|---|
| [Google Translate TTS](https://www.home-assistant.io/integrations/google_translate/) (core) | Cloud, unofficial | Free, no key | No (not documented) | `en` + `co.uk` TLD for a UK accent. Default on new installs. |
| [Edge TTS](https://github.com/hasscc/hass-edge-tts) (HACS, 490 stars) | Cloud, unofficial | Free, no key | Not documented | Many neural voices incl. en-GB. Can break if Microsoft changes the endpoint. |
| [Google Cloud TTS](https://www.home-assistant.io/integrations/google_cloud/) (core) | Cloud, official | Free: 4M chars/month Standard/WaveNet, 1M Neural2, 1M Chirp 3 HD ([pricing](https://cloud.google.com/text-to-speech/pricing)) | Yes, Chirp 3 HD only, sentence by sentence | Needs billing enabled and a service-account JSON. Auto-charges past free tier; set a budget alert. |

Recommendation: Groq STT + Google Cloud Chirp 3 HD (streaming cuts LLM reply latency). Fall back to Edge TTS if you do not want a billing account.

### Local reference (flagged local)

- Wyoming faster-whisper (`small` or `base-int8`) on a laptop CPU: roughly 1-3 s per short command (unverified estimate). Hackaday's Dot 3 builder found local Whisper too slow on their box and used Speech-to-Phrase ([Hackaday](https://hackaday.com/2026-10-31/rooting-an-amazon-echo-dot/)).
- Speech-to-Phrase: fast, fixed command vocabulary only, no free text ([HA blog](https://home-assistant.io/blog/2025/02/13/voice-chapter-9-speech-to-phrase)).
- Piper TTS: fast on CPU, streams with LLM output since 2025.7 ([forum](https://community.home-assistant.io/t/piper-tts-no-streaming-w-llm/917374)).

## 4. Conversation agent

- **OpenRouter** ([docs](https://www.home-assistant.io/integrations/open_router/)): core since 2025.8. Conversation agent and AI Task. Options: model, instructions (templated), AI tools (Device control = exposed entities only, works for satellites; "Home Assistant" = everything but admin-only, not for voice satellites), reasoning level.
- **MCP client** ([docs](https://www.home-assistant.io/integrations/mcp/)): core since 2025.2. HA is the client; Streamable HTTP first, SSE fallback; no stdio (use `mcp-proxy`); OAuth supported; tools only (no prompts/resources); tool list polled every 30 min. You then pick the MCP server's tool set under the agent's AI tools, alongside Device control. A FastMCP server over Streamable HTTP fits this.
- Whether the OpenRouter agent's AI tools list shows MCP tool sets: the MCP page says any AI conversation agent; the OpenRouter page lists only the two built-ins. Very likely yes, unverified.
- **Prefer handling commands locally** ([voice docs](https://www.home-assistant.io/voice_control/)): built-in agent tries every command first; only unmatched ones go to the LLM. Turn on.

## 5. Latency estimate (unverified, assembled from parts)

| Stage | Estimate |
|---|---|
| Wake word detect (Amazon engine, on Echo) | 0.2-0.5 s |
| End-of-speech detection (HA VAD silence) | 0.7-1.0 s |
| Upload + Groq Whisper turbo on a 2-4 s clip (216x realtime) | 0.3-0.8 s |
| Local intent match | <0.1 s |
| OpenRouter, fast model, time to first sentence | 0.5-2 s |
| Extra round trip if the LLM calls a tool | +1-2 s |
| TTS first audio (Chirp 3 streaming / Edge full synth) | 0.3-0.6 s / 0.5-1.5 s |
| Echo fetches URL and starts playback | ~0.2 s |

Totals from when you stop talking: device command ~1.5-2.5 s, LLM answer ~2.5-5 s, LLM with tool call ~4-7 s. echo-dot-assist reports replies start before TTS_START with streaming TTS ([PLAN.md](https://github.com/Gamer92000/echo-dot-assist/blob/main/PLAN.md)).

## Open questions / unverified

- XDA thread content (403): exact unlock commands, case-opening guide, kamakiri version advice after #298.
- Case opening tools (Torx size, clip locations) for D9N29T.
- Whether a ~2022 donut build behaves any differently in kamakiri (inferred fine from anti-rollback table).
- UK tool prices are rough.
- Groq free-tier limit conflict (100 req/day vs 28,800 s/day); check the account Limits page.
- Google Cloud STT free tier figure.
- Edge TTS and Google Translate TTS streaming support; both unofficial endpoints.
- OpenRouter agent plus MCP tool set selection, test once.
- Custom Wyoming server instead of HA: untested.
- All latency numbers; measure with HA's pipeline debug view.
- Whether #454 (35 h OOM reboot) fix has landed in main.
