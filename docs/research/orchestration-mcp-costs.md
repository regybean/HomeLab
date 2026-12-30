# Orchestration, MCP, agent harness, voice and running costs

Researched 2026-12-30. Prices change often; recheck before buying. USD to GBP uses 0.78 (unverified, recheck).

## Summary

- **Core hub: Home Assistant OS on the Pi.** It has local integrations for WiZ, Google TV and PS5 (via an app), iCloud calendar via CalDAV, an official MCP server, and an OpenRouter conversation agent. IFTTT, n8n and Node-RED are weaker fits: IFTTT polls hourly on free, n8n wants 1 to 2 GB RAM and duplicates what HA does, Node-RED is fine but has no device integrations of its own.
- **The "if this then that" app you remember is IFTTT.** It is now at ifttt.ai. Free tier: 1,000 credits a month, applets run hourly. Too slow for room automation.
- **MCP:** HA ships an MCP server at `/api/mcp` (OAuth). Claude Code connects with `claude mcp add --transport http`. claude.ai and Claude Desktop connectors call from Anthropic's cloud, so HA must be reachable on public HTTPS (Tailscale Funnel, free, or Nabu Casa, £6.50/month).
- **Keep adding actions** by writing HA scripts and exposing them. Build a custom TypeScript MCP server only for things HA cannot do (camera vision, laptop control).
- **Claude Code works with OpenRouter** (`ANTHROPIC_BASE_URL=https://openrouter.ai/api`). It needs 4 GB+ RAM and ARM64, and does not install on HA OS. Run it on the laptop, not the Pi.
- **Do not run Claude Code per voice command.** Its large system prompt costs about 10x a direct call. Use HA Assist with the OpenRouter agent and a cheap model (Claude Haiku 5.5: about £0.22/month at 20 commands/day). Keep Claude Code for building and maintaining the system.
- **Voice, all cloud:** STT on Groq whisper-large-v3-turbo (about £0.05/month) or Deepgram ($200 free credit). TTS on Google Cloud TTS (4M chars/month free on Standard/WaveNet). OpenRouter now also has STT and TTS endpoints. Wake word engines are local models; use push-to-talk from the iPhone instead.
- **Budget: about £1.50/month is achievable, but the Pi's electricity is the biggest line** (about £0.72 to £1.19/month at 3 to 5 W on the Jan 2027 cap). Above about 8 W, or with Claude Code per command, or with Nabu Casa, you go over £2.

| Item | Monthly (GBP) |
|---|---|
| Pi 5 at 5 W, 32.69p/kWh | 1.19 |
| LLM: Haiku 5.5 via HA OpenRouter agent, 600 commands | 0.22 |
| STT: Groq whisper turbo, 600 x 5 s (10 s min billed) | 0.05 |
| TTS: Google Cloud TTS free tier | 0.00 |
| Tailscale Personal, HA, MCP | 0.00 |
| **Total** | **about 1.46** |

## 1. Orchestration options

### IFTTT
- Moved to ifttt.ai. Free: $0, 1,000 credits/month, applets check "every hour". Starter $4.99/month runs every 15 min, Pro $7.99 every 5 min. Unlimited applets on every plan; webhooks included on all plans. https://ifttt.ai/plans
- Fit: poor. Hourly polling cannot do "light on when I enter". A paid plan alone blows the budget.

### Apple Shortcuts personal automations
- Triggers include time of day, arriving at a location, opening an app. They can be set to "run without asking". https://support.apple.com/guide/shortcuts/intro-to-personal-automation-apd690170742/ios
- Fit: good as the phone-side trigger (widget, location), calling HA or a webhook. Not a hub. Covered in more detail in `calendars-and-phone-voice.md`.

### n8n
- Licence is the Sustainable Use License: free for "internal business purposes or for non-commercial or personal use"; you may not resell it. https://github.com/n8n-io/n8n/blob/master/LICENSE.md
- n8n recommends a 64-bit Linux host. https://docs.n8n.io/deploy/host-n8n/install-options/production-requirements.md
- RAM: n8n's own example sizing is about 320 MB to 2 GB plus a database, and about 100 MB idle on n8n Cloud. https://docs.n8n.io/deploy/host-n8n/deploy-as-an-oem-integration/prerequisites.md . A third-party benchmark measured 860 MB idle and advises 2 GB minimum (unverified, not primary). https://www.hostinger.com/tutorials/n8n-benchmark
- Fit: overlaps HA. Worth it only if you want visual workflows for cloud APIs. Skip for now.

### Node-RED
- Installs on Raspberry Pi OS with one script; docs suggest `--max-old-space-size=256` on Pi because of limited memory. No 32-bit builds from Node v24. https://nodered.org/docs/getting-started/raspberrypi
- Fit: fine as an HA app for flow-style logic, but optional. HA automations cover the plan.

### Home Assistant
- HA OS on Pi 4 or Pi 5 with at least 2 GB RAM and a 32 GB A2 microSD. https://www.home-assistant.io/installation/raspberrypi
- HA OS includes Supervisor and supports apps (formerly add-ons) with one-click updates. Container has no app support and you update it yourself. https://www.home-assistant.io/installation/how-home-assistant-runs/
- Integrations:
  - **WiZ:** local push, no bridge. Supports occupancy sensors only when linked to a device and after a motion event; after manual control the sensor is disabled for 30 min by default. https://www.home-assistant.io/integrations/wiz/
  - **Google TV:** Android TV Remote integration. Power on/off, volume, launch apps by deep link, send key presses, text input. Local, needs pairing. https://www.home-assistant.io/integrations/androidtv_remote/
  - **PS5:** core PlayStation Network integration (since 2025.7) is cloud polling and read-only: online status, now playing, trophies. No power control. https://www.home-assistant.io/integrations/playstation_network/ . For wake/rest, the community `ps5-mqtt` app (needs an MQTT broker, Remote Play pairing). https://github.com/FunkeyFlo/ps5-mqtt
  - **iCloud calendar:** CalDAV integration lists iCloud as tested, URL `https://caldav.icloud.com/`, may need an app-specific password. Read/write not stated. https://www.home-assistant.io/integrations/caldav/
  - **Weather:** Met.no is HA's default weather integration (from knowledge; unverified here).
  - **OpenRouter:** conversation agent and AI task, can control exposed entities. Added 2025.8. https://www.home-assistant.io/integrations/open_router/
- Assist voice pipeline: can use OpenAI integration for STT (`gpt-4o-mini-transcribe` default) and TTS (`gpt-4o-mini-tts`). https://www.home-assistant.io/integrations/openai_conversation/ . Nabu Casa's cloud includes STT/TTS and remote access for £6.50/month or £65/year. https://www.nabucasa.com/pricing/

### Recommendation
HA OS on the Pi as the single hub. Reasons: it already has the device integrations, it is the MCP server, and Assist gives a voice pipeline with cloud STT/TTS and an OpenRouter agent. Add Node-RED or n8n later only if HA automations get painful.

## 2. MCP

### HA MCP server (official)
- Endpoint `/api/mcp`. Tool sets: "Device control" (entities exposed to voice assistants, at `/api/mcp/assist`) and "Home Assistant" (whole system incl. scripts and automations, admin-only). https://www.home-assistant.io/integrations/mcp_server/
- Auth is OAuth 2.0 with PKCE. Clients needing RFC 7591 Dynamic Client Registration may not register automatically. No sampling or notifications. Claude Code example uses HTTP transport and needs HTTPS. Claude Desktop / claude.ai add it as a custom connector and connect from the cloud, so the instance must be reachable from the internet. (same source)

### HA MCP client
- HA can call external MCP servers and give their tools to its conversation agent. Streamable HTTP first, SSE fallback; stdio servers need a proxy like mcp-proxy. OAuth supported. Tools only. https://www.home-assistant.io/integrations/mcp/
- This is how a custom server (camera, laptop) becomes usable from voice too.

### Community HA MCP servers
- `homeassistant-ai/ha-mcp`: unofficial, 95+ tools, Python, runs as HA app, Docker or PyPI. https://github.com/homeassistant-ai/ha-mcp
- `tevonsb/homeassistant-mcp`: TypeScript, long-lived token. https://github.com/tevonsb/homeassistant-mcp
- Start with the official one; switch if you need config editing tools.

### Connecting Claude Code to a remote MCP server
- `claude mcp add --transport http <name> <url>`; bearer tokens via `--header "Authorization: Bearer ..."`; OAuth via `claude mcp login <name>`; pre-registered clients via `--client-id`, `--client-secret`. SSE is deprecated. https://code.claude.com/docs/en/mcp

### Reaching the Pi
- Tailscale Personal: free, up to 6 users, unlimited user devices, non-commercial. https://tailscale.com/pricing
- Tailscale Funnel exposes a service on public HTTPS, available on all plans, ports 443/8443/10000 only, bandwidth-limited. https://tailscale.com/kb/1223/funnel
- Claude Code on the laptop can use the tailnet address directly. claude.ai / Claude Desktop connectors need Funnel (or Nabu Casa).

### Keep adding actions
- **Default: HA scripts.** Write a script, expose it; the "Home Assistant" tool set can run scripts (admin-only), and exposed entities appear in "Device control". No code to deploy.
- **Custom TS MCP server** for non-HA things. Official SDK v2: packages `@modelcontextprotocol/server` and `@modelcontextprotocol/node` (Streamable HTTP), tools via `server.registerTool(name, {description, inputSchema}, handler)`, schemas in Zod v4. https://github.com/modelcontextprotocol/typescript-sdk
- Register the custom server in both Claude Code and HA's MCP client so voice and Claude Code see the same tools.

## 3. Claude Code as harness

- Headless: `claude -p "..."` with `--output-format json` (includes `total_cost_usd`), `--allowedTools`, `--permission-mode`, `--mcp-config`. `--bare` skips CLAUDE.md, hooks and auto-discovered MCP, and in bare mode the subscription login is not used. https://code.claude.com/docs/en/headless
- Agent SDK (TS/Python) wraps the same loop. Anthropic does not allow third-party products to offer claude.ai login; use API keys. https://code.claude.com/docs/en/agent-sdk/overview
- Requirements: 4 GB+ RAM, x64 or ARM64, Debian 10+/Ubuntu 20.04+. npm platforms include `linux-arm64`. https://code.claude.com/docs/en/setup . So a 4 GB+ Pi on 64-bit Raspberry Pi OS can run it, but not alongside HA OS (appliance OS; from knowledge).
- OpenRouter: set `ANTHROPIC_BASE_URL=https://openrouter.ai/api` (not `/api/v1`), `ANTHROPIC_AUTH_TOKEN=<openrouter key>`, `ANTHROPIC_API_KEY=""`. Only Anthropic models are guaranteed to work; others "may not work correctly". https://openrouter.ai/docs/guides/guides/claude-code-integration
- Webhook trigger: no built-in webhook listener. A small HTTP service (or HA `shell_command`) would run `claude -p`. Unverified design, not a documented feature.

### Cost per command (OpenRouter prices from `https://openrouter.ai/api/v1/models`, fetched 2026-12-30)

| Model | Input $/M | Output $/M | Cache read $/M | Cache write $/M |
|---|---|---|---|---|
| anthropic/claude-haiku-5.5 | 0.10 | 0.50 | 0.01 | 0.125 |
| anthropic/claude-haiku-4.5 | 1.00 | 5.00 | 0.10 | 1.25 |
| google/gemini-3.1-flash-lite | 0.25 (audio 0.50) | 1.50 | 0.025 | 0.083 |
| deepseek/deepseek-v4.1-flash | 0.05 | 0.24 | 0.018 | n/a |

Assumptions (estimates, unverified):
- **Direct agent (HA OpenRouter agent):** 2 calls x 2,000 input tokens (prompt, exposed entities, tools) + 150 output.
- **Claude Code `-p`:** about 25k token first turn (system prompt + tools), written to cache, plus 2 more turns reading 50k from cache, 400 output. Cache TTL is short, so each voice command starts mostly cold.

| Path | Model | $/command | $/month (600) | £/month |
|---|---|---|---|---|
| Direct agent | Haiku 5.5 | 0.00048 | 0.29 | 0.22 |
| Direct agent | Gemini 3.1 Flash Lite | 0.0012 | 0.74 | 0.57 |
| Direct agent | DeepSeek v4.1 Flash | 0.00024 | 0.14 | 0.11 |
| Direct agent | Haiku 4.5 | 0.0048 | 2.85 | 2.22 |
| Claude Code -p | Haiku 5.5 | 0.0038 | 2.28 | 1.78 |
| Claude Code -p | Haiku 4.5 | 0.038 | 22.80 | 17.80 |

Subscription vs API: Claude Code needs Pro/Max/Team/Enterprise or Console, or a third-party provider. https://code.claude.com/docs/en/setup . If you already pay for a subscription, interactive build sessions cost nothing extra; voice traffic should go through OpenRouter pay-per-token.

## 4. Voice pipeline (cloud only)

### STT
| Service | Price | Per 5 s command | Source |
|---|---|---|---|
| OpenAI gpt-4o-mini-transcribe | $0.003/min | ~$0.00025 | https://developers.openai.com/api/docs/pricing |
| OpenAI whisper-1 | $0.006/min | ~$0.0005 | same |
| Groq whisper-large-v3-turbo | $0.04/hour, 10 s minimum billed | $0.00011 | https://console.groq.com/docs/speech-to-text |
| Deepgram Nova-3 | $0.0043/min pre-recorded; $200 free credit, no card | free for years | https://deepgram.com/pricing |
| OpenRouter openai/gpt-transcribe | $0.0045/min | ~$0.0004 | https://openrouter.ai/openai/gpt-transcribe |

- OpenRouter supports audio input to chat models (`input_audio`), plus `/api/v1/audio/transcriptions` and `/api/v1/audio/speech`. https://openrouter.ai/docs/guides/overview/multimodal/audio
- Option: send audio straight to an audio-capable model (Gemini 3.1 Flash Lite, $0.50/M audio tokens) and skip a separate STT step. Token count per second of audio not checked (unverified).
- Groq free-tier rate limits not confirmed (unverified).

### TTS
| Service | Free | Paid | Source |
|---|---|---|---|
| Google Cloud TTS Standard/WaveNet | 4M chars/month | $4/M chars | https://cloud.google.com/text-to-speech/pricing |
| Google Neural2 / Chirp 3 HD | 1M chars/month | $16 / $30 per M | same |
| OpenAI tts-1 | none | $15/M chars | https://developers.openai.com/api/docs/pricing |
| ElevenLabs | 10,000 credits/month (~10k chars), no commercial licence | Starter $6/month | https://elevenlabs.io/pricing |
| Deepgram Aura-2 | from $200 credit | $0.030/1k chars | https://deepgram.com/pricing |

At 600 replies x 100 chars = 60k chars/month, Google's free tier covers it with room to spare. OpenAI tts-1 would be about $0.90/month. Google requires billing enabled and charges automatically past the free tier.

- **Piper** is a local TTS model; it breaks the no-local-models rule.

### Wake word
- openWakeWord is a local model (Pi 3 core runs 15 to 20 models). Code Apache-2.0, pre-trained models CC BY-NC-SA 4.0. https://github.com/dscripka/openWakeWord
- Porcupine is also local; free-tier terms not confirmed (pricing page fetch failed, unverified).
- Both break the no-local-models rule. Use push-to-talk: iPhone widget or Shortcut, or a button on the Pi mic.

### HA Assist with cloud STT/TTS
Pipeline: STT (OpenAI integration, or Nabu Casa) -> conversation agent (OpenRouter integration) -> TTS (OpenAI or Google Cloud). Sources above. Whether HA has a first-party Groq STT or Google Cloud TTS integration was not checked (unverified).

## 5. Running costs

### Electricity price (Ofgem cap, GB average, Direct Debit)
| Period | Unit rate | Standing charge |
|---|---|---|
| 1 Jan to 31 Mar 2026 | 27.69p/kWh | 54.75p/day (secondary sources) |
| 1 Oct to 31 Dec 2026 | 26.32p/kWh | 54.83p/day |
| 1 Jan to 31 Mar 2027 | 32.69p/kWh | 54.77p/day |

Sources: https://www.ofgem.gov.uk/news/changes-energy-price-cap-between-1-january-and-31-march-2026 , https://www.ofgem.gov.uk/your-energy-supply/your-energy-bill/energy-price-cap-unit-rates-and-standing-charges , https://www.ofgem.gov.uk/news/changes-energy-price-cap-between-1-january-and-31-march-2027 . Ofgem notes the 2027 figures are not directly comparable because VAT was removed from electricity bills. The jump to 32.69p looks odd given that; recheck. Standing charge is paid anyway, so only the unit rate counts for the Pi.

### Pi power
- Official Raspberry Pi blog: every model idled at 2.6 to 3.1 W with keyboard and display. https://www.raspberrypi.com/news/reducing-raspberry-pis-carbon-footprint-with-the-right-low-power-modes/
- Jeff Geerling measured Pi 5 idle 1.8 W on the official PSU, up to 3 W on another PSU. https://www.jeffgeerling.com/blog/2023/reducing-raspberry-pi-5s-power-consumption-140x/
- Pi 4 and 5 are close at idle. Camera, USB SSD, mic and steady load push it up; 5 W is a reasonable planning figure (estimate).

| Average draw | kWh/month | @26.32p | @32.69p |
|---|---|---|---|
| 3 W | 2.19 | £0.58 | £0.72 |
| 5 W | 3.65 | £0.96 | £1.19 |
| 8 W | 5.84 | £1.54 | £1.91 |

Pi electricity alone does not blow £2, but at 8 W it uses nearly all of it.

### Total monthly cost

| Line | Lean | Likely | Over budget |
|---|---|---|---|
| Pi electricity | 3 W: £0.72 | 5 W: £1.19 | 8 W: £1.91 |
| LLM | DeepSeek direct: £0.11 | Haiku 5.5 direct: £0.22 | Claude Code -p Haiku 5.5: £1.78 |
| STT | Deepgram credit: £0 | Groq turbo: £0.05 | OpenAI mini: £0.12 |
| TTS | Google free: £0 | Google free: £0 | OpenAI tts-1: £0.70 |
| Remote access | Tailscale: £0 | Tailscale: £0 | Nabu Casa: £6.50 |
| **Total** | **£0.83** | **£1.46** | **£4.51 to £11.01** |

Not included: camera vision. Sending a frame to a vision model every 5 minutes is about 8,640 images/month; at roughly 1,000 tokens each on Haiku 5.5 that is about $0.86 (£0.67) a month (estimate). Event-triggered frames only will be needed to stay under £2.

## Open questions / unverified

- Pi model and RAM unknown. Claude Code needs 4 GB+; HA needs 2 GB+.
- USD to GBP rate (0.78 assumed).
- Ofgem Jan to Mar 2027 rate of 32.69p alongside VAT removal; recheck.
- Claude Code system prompt size per `-p` call (25k assumed); measure with `--output-format json` and `total_cost_usd`.
- Gemini audio tokens per second.
- Groq free-tier limits; Porcupine free tier.
- Whether HA CalDAV can write events to iCloud.
- Whether HA has native Groq STT or Google Cloud TTS integrations, or needs a custom integration.
- Whether HA's MCP server OAuth works with Claude Code without DCR, or needs `--client-id`.
- iPhone 15 (non-Pro) has no Action Button (from knowledge); trigger via widget, Back Tap or Siri instead.
- n8n RAM on Pi not measured from a primary source.
