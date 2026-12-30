# Voice front end, Home Assistant, orchestration, routing and web search

Researched 2026-12-30. Builds on `orchestration-mcp-costs.md` and `calendars-and-phone-voice.md`; it does not repeat them. Hub is now an always-on Ubuntu laptop with Docker, not a Pi. Electricity is ignored. Prices in USD unless stated; £ uses 0.78 (unverified). Anything not checked against a primary source is marked **unverified**.

## Summary and recommendations

1. **Voice front end: use the Claude iOS app with one custom connector pointing at your own FastMCP server.** It works on the Free plan. Free allows one custom connector, includes web search, and voice mode can use connected tools. Cost is £0 on Free, or nothing extra if you already pay for Pro. The connector must be on public HTTPS port 443; Tailscale Funnel (free) does this. Auth can be a static bearer token, so no OAuth server is needed.
2. **Make that one connector a gateway.** Free allows only one custom connector, so a single FastMCP server should expose everything: HA actions (proxied), reminders, camera log, "run Claude Code task". Claude does the routing itself by picking tools. No separate router is needed on this path.
3. **ChatGPT is the weaker front end.** OpenAI's help centre now lists custom MCP servers only for Business and Enterprise/Edu, on web. Plus is unclear, Free is excluded, and you cannot add a server from mobile. Skip it.
4. **Keep a custom Shortcut widget as the fallback path** (Dictate, POST to laptop over Tailscale, Speak). It costs fractions of a penny per request with Haiku 5.5 or DeepSeek on OpenRouter, and it is the only path where you control routing and logs end to end.
5. **Use Home Assistant (Container, in Docker on the laptop) for devices, and a Python service for everything else.** HA gives you WiZ, Google TV, PSN status, phone push, a to-do list, calendar import and weather with no code. It is also the only practical way to use a flashed Echo Dot, because the firmware makes the Echo an ESPHome voice satellite that only HA can drive. Your Python service handles camera plus Jev, TimeTree export, reminders logic and the MCP gateway.
6. **Orchestration: no workflow engine.** HA automations cover device and time rules. The Python service uses a scheduler (APScheduler) for camera polling and checks. Add n8n only if you later want visual flows; it is free for personal use and has MCP server and client nodes.
7. **Jev can route text but cannot extract arguments.** A Jev Choice question can pick between "home action / web question / agentic task / reminder" for about $0.00001 a request. It only picks from fixed options, so "remind me at 6 to take the washing in" still needs a parser (Python `dateparser`) or an LLM for the time and text. Use Jev for the camera and as an optional cheap pre-filter on the Shortcut path, not as the main router.
8. **General questions by voice: cheapest robust path is the Claude app's built-in web search** (free inside plan limits). On the Shortcut path, use Haiku 5.5 plus a free search API (Tavily 1,000 free credits a month, no card; or Brave $5 free credit a month, card needed). That is about $0.0005 to $0.001 a question. Perplexity Sonar on OpenRouter is about $0.0055 a question and needs no glue code.
9. **Claude Code headless (`claude -p`) on your own Pro subscription is allowed** for your own use with the unmodified binary. Free does not include Claude Code. Without Pro, run it through OpenRouter at pay-per-token rates (estimates in the earlier doc: about $0.004 per short task on Haiku 5.5).

### Monthly cost of the recommended stack

| Line | Monthly |
|---|---|
| Claude app (Free) or existing Pro | £0 extra |
| Tailscale Personal + Funnel | £0 |
| Home Assistant Container, HA iOS push (500/day free) | £0 |
| Shortcut fallback, 300 requests on Haiku 5.5 | about £0.10 |
| Web questions on Shortcut path, 150 via Haiku 5.5 + Tavily free | about £0.06 |
| Jev routing pre-filter, 300 requests | under £0.01 |
| Camera on Jev (from `camera-and-vision.md`) | £0.10 to £0.50 |
| **Total** | **about £0.25 to £0.70** |

## 1. Claude iOS app as front end

**Custom connectors.** https://support.claude.com/en/articles/11175166-get-started-with-custom-connectors-using-remote-mcp
- Available on Free, Pro, Max, Ultra, Team, Enterprise. "Free users are limited to one custom connector."
- Works "across every Claude client, including claude.ai, Claude Desktop, Cowork, and the mobile apps."
- Claude connects from Anthropic's cloud. The server "must be reachable over the public internet from Anthropic's IP ranges" and "on the standard HTTPS port (443)". Tailscale Funnel supports port 443 and is free (see earlier doc). You can also firewall-allowlist Anthropic's IP ranges.
- Sign-in options: "OAuth", "API key" (Bearer prefix added automatically, other headers allowed), or "No sign-in". So a personal server can use a long random bearer token. Do not run it authless on a public Funnel URL.

**Voice mode.** https://support.claude.com/en/articles/11101966-use-voice-mode
- "In voice mode, Claude can use the tools you've connected." Lists "Using web search and the tools you've connected."
- "On the Free plan you can connect one tool, and paid plans can connect more." Voice usage counts toward plan limits.
- The page names built-in connectors (Gmail, Calendar, Slack). It does not say custom connectors by name. **Unverified** for custom connectors; test it first, it decides this whole design.
- Audio output routing is not documented. Voice mode plays on the phone (or a paired Bluetooth/AirPlay speaker, **unverified**).

**Widget and "Ask Claude".** https://support.claude.com/en/articles/10263469-use-claude-app-intents-shortcuts-and-widgets-on-ios
- Widget buttons: new chat, microphone ("open the app in dictation mode"), camera.
- "Ask Claude" works from Siri, Spotlight, Share and Shortcuts. Uses the app's default model and counts toward usage. Whether it can call connectors is not stated (**unverified**).
- New: Claude can build custom Home Screen widgets (beta from 14 Dec 2026, Pro/Max/Ultra, iOS 26.4+). Press reports say they refresh every 15 to 60 min and some connectors are not yet supported. Could be a cheap "today" widget later. https://techrepublic.com/article/news-claude-custom-iphone-widgets-how-to , https://www.macworld.com/article/3313207/creating-custom-widgets-for-your-iphone-is-now-as-easy-as-asking-claude.html (third-party)

**Web search per plan.** Free includes "Search the web, create files, and run code"; counts toward usage limits. https://claude.com/pricing , https://support.claude.com/en/articles/10684626-enabling-and-using-web-search

**Cost.** Free $0. Pro $20/month monthly or $17/month annual; Pro includes Claude Code, Free does not. https://claude.com/pricing . UK price in GBP not checked (**unverified**).
- If you already have Pro: £0 extra, more connectors, better models in voice.
- If you do not: Free covers this design if one custom connector works in voice. Free voice uses Haiku and has tight limits.

**Single-connector design.**
- One FastMCP server on the laptop, behind Funnel, bearer token.
- Tools: `home_action` (calls HA REST API or proxies HA's MCP server), `add_reminder`, `list_today`, `room_log`, `announce` (HA `tts.speak` on the Echo), `run_agent_task` (queues a `claude -p` job).
- FastMCP can proxy or mount other MCP servers, so HA's own `/api/mcp` can sit behind the gateway (from knowledge, **unverified** for current FastMCP version).

## 2. ChatGPT iOS app as front end

- **Custom MCP servers:** OpenAI's help centre says "Custom MCP server connections and full MCP support are available for ChatGPT Business and Enterprise/Edu customers on ChatGPT web." FAQ: "Can I connect custom MCP servers on mobile? No - web only." https://help.openai.com/en/articles/12584461-connecting-custom-mcp-servers-in-chatgpt
- **Plus/Pro:** conflicting. An OpenAI staff post (1 Oct 2026) says developer mode was removed and "all eligible users can now connect custom MCP servers" at chatgpt.com/plugins, without naming plans. https://community.openai.com/t/developer-mode-missing-from-security-login-on-chatgpt-pro/1402157/10 . Several user threads report the option missing on personal accounts. A Dec 2026 feature request asks for Free support. https://community.openai.com/t/support-custom-mcp-server-connections-for-chatgpt-free-users-and-on-android/1428282 . Treat Free as no, Plus as **unverified**.
- **Developer mode details:** auth "OAuth", "No authentication"; transports "SSE and streaming HTTP"; "Write actions by default require confirmation". https://developers.openai.com/api/docs/guides/developer-mode.md
- **Voice with apps:** "During a Live conversation, ask ChatGPT to use a plugin available to your account." Live "can also use web search and memory". Free gets "Limited access". https://help.openai.com/en/articles/20001274-chatgpt-voice . Release notes say Live got plugin support on iOS in Sept 2026 (search summary of https://help.openai.com/en/articles/6825453-chatgpt-release-notes , **unverified** directly).
- **Widgets / Siri:** not covered in the voice help page (**unverified**).
- **Verdict:** no reliable free path to your own MCP server. Write actions need confirmation each time.

## 3. Front end comparison

| | (a) Claude app + MCP | (b) ChatGPT app + MCP | (c) Shortcut widget to laptop to OpenRouter | (d) Flashed Echo Dot via HA |
|---|---|---|---|---|
| Monthly cost | £0 (Free) or existing Pro | Business plan per help centre; Plus unclear; Free no | about £0.10 to £0.30 | £0 hardware you own; LLM via HA agent about £0.10 to £0.20; STT/TTS see earlier doc |
| Latency (estimate, **unverified**) | 3 to 8 s (cloud voice, tool call through Funnel) | similar to (a) | 2 to 4 s (on-device dictation, one LLM call) | 2 to 4 s |
| Speaks through room speaker | Not directly; can call an `announce` tool that speaks on the Echo | Same as (a) | Phone only, unless laptop also plays TTS on the Echo | Yes |
| Works away from home | Yes | Yes | Yes, over Tailscale | No |
| Proactive notifications | No (app cannot be pushed by your server) | No | Not from Shortcut; use HA push or ntfy | Yes, HA can announce on it |
| Web search | Built in | Built in | You add a search API | Through your agent's tools |
| Effort | Low: FastMCP server, Funnel, token | Medium, and plan risk | Medium: endpoint plus routing code | High: open case, solder, flash; needs HA |

Notes:
- (a) and (d) complement each other: phone voice through Claude, room voice through the Echo, both hitting the same tools. Claude can trigger speech in the room via the `announce` tool.
- Notifications are a separate channel in every option: HA Companion push (500 per device per day, free) https://companion.home-assistant.io/docs/notifications/notification-details/ , or ntfy. Self-hosted ntfy needs `upstream-base-url` set to ntfy.sh for instant iOS delivery, and the iOS banner then shows only "New message". https://docs.ntfy.sh/config/#ios-instant-notifications . HA push is simpler.
- Echo Dot 3 (D9N29T) is supported by echo-dot-assist but needs the case opened, wires on test pads, and Fire OS 6574.1 only (see `alexa-repurpose.md`). An Echo unpowered for 4 years may still be on old firmware; check before powering it on Wi-Fi, so it cannot auto-update (**unverified** advice).

## 4. What Home Assistant buys vs a custom Python service

HA cost: £0 self-hosted. Nabu Casa (£6.50/month) is optional; skip it since Tailscale covers remote access. https://www.nabucasa.com/pricing/

Install on the laptop: **HA Container** with Docker Engine (`network_mode: host`, `privileged: true`). Container "does not have access to apps" (add-ons), so anything that was an add-on (MQTT broker, ESPHome builder) runs as its own container. HA OS in a VM is the official recommendation but adds a hypervisor. https://www.home-assistant.io/installation/linux

| Piece | With HA | Without HA (custom Python) |
|---|---|---|
| WiZ bulbs | Core integration, local push. Signing key field merged 30 Dec 2026, next release (see `wiz-and-presence.md`). SpaceSense occupancy sensor from 2026.6 | pywizlight with `signing_key`; write your own push listener and occupancy logic |
| Google TV | Android TV Remote integration: power, volume, apps, keys | `androidtvremote2` library (from knowledge, **unverified**), pairing code yourself |
| PS5 status | PlayStation Network integration, cloud polling, read-only | PSN unofficial API library; more work |
| Echo Dot satellite | Required. Flashed Echo shows up as an ESPHome device with Assist pipeline | Not realistic: you would reimplement the ESPHome voice protocol |
| Dashboard | Built-in dashboards, any browser on the laptop screen | Build a web page |
| To-do list | Local To-do integration, exposed to voice (from knowledge, **unverified** docs not fetched) | SQLite table plus tool |
| iCloud calendar | CalDAV integration (read; write unclear) | Python `caldav` |
| TimeTree ICS | Remote Calendar integration reads an ICS URL, read-only, refreshes every 24 h by default (you can poll yourself). https://www.home-assistant.io/integrations/remote_calendar/ . Exporter still custom | Exporter plus `icalendar` parsing |
| Weather | Open-Meteo / Met.no core integrations, no key | `httpx` call to Open-Meteo |
| Phone push | Companion app, free, 500/day | ntfy or Pushover (Pushover is paid) |
| Timed rules (dim lights, bedtime) | Automations UI, no code | APScheduler jobs |
| MCP | Official MCP server (`/api/mcp`) and MCP client (can use your FastMCP tools from HA Assist) | FastMCP only |
| Camera + Jev | Not covered; custom code either way | Custom |
| Reminders by voice | To-do plus automation, or custom | Custom |
| Claude Code jobs | Not covered | Custom |

**Recommendation: use HA.** It turns about six integrations into config, and the Echo plan needs it anyway. Keep the Python service small: camera loop, Jev calls, TimeTree export, reminder parsing, Claude Code job runner, and the FastMCP gateway. The Python service publishes results to HA (REST API `POST /api/states/sensor.room_activity` or MQTT), and HA does the notify and light rules.

## 5. Workflow orchestration on an 8 to 16 GB laptop

RAM is no longer a constraint, so pick on moving parts.

| Tool | Licence / cost | Fit | Notes |
|---|---|---|---|
| Plain Python (APScheduler + FastAPI/FastMCP) | MIT, free | Best for camera loop, checks, gateway | One process, easy to test. APScheduler 3.x stable; 4.x status **unverified** |
| HA automations | Apache 2.0, free | Best for device and time rules | Already there if you run HA |
| n8n | Sustainable Use License: free for "non-commercial or personal use" https://github.com/n8n-io/n8n/blob/master/LICENSE.md | Optional | MCP Server Trigger (auth None, OAuth2, Bearer, Header; SSE and streamable HTTP, no stdio), MCP Client Tool and AI Agent nodes. https://docs.n8n.io/integrations/builtin/core-nodes/n8n-nodes-langchain.mcptrigger/ |
| Node-RED | Apache 2.0, free | Optional | Mature HA nodes; no AI agent focus |
| Windmill | AGPLv3 community edition, free internal use; needs Postgres; "1 worker per 1 vCPU and 1-2 GB RAM" https://github.com/windmill-labs/windmill | Overkill | Has an MCP server; Python scripts with schedules |
| Activepieces | MIT community edition https://github.com/activepieces/activepieces | Overkill | Pieces become MCP servers |
| Prefect, Temporal | Open source | Overkill | Built for data pipelines and durable distributed workflows |

Flows:
- **Scheduled checks** (washing on rack, desk time, bedtime): HA automation if the inputs are HA entities; APScheduler job if they need the camera.
- **Camera event to Jev to rule to notify:** Python loop. OpenCV motion gate, then Jev on changed frames, then write `sensor.room_activity` to HA. HA automation decides and notifies. Rules stay visible in HA.
- **Voice routing:** Claude app picks tools itself. Echo voice goes through HA Assist with an OpenRouter agent that sees HA entities plus your FastMCP tools via HA's MCP client. Shortcut path hits a FastAPI endpoint in the Python service.

**Recommendation:** HA + one Python service. Two containers plus Mosquitto only if you choose MQTT. No n8n at the start.

## 6. Routing with Jev vs a cheap LLM

**Jev on text.** Jev accepts text input ("a string, a JSON object, or an array of text values") and Choice questions return `choice`, `confidence` and per-option `probabilities`. https://docs.typesafe.ai/models.md , https://docs.typesafe.ai/introduction/quickstart.md
- TypeSafe has routing patterns and cookbooks: confidence routing, probability routing, support triage with a Route operation, and a Pydantic AI assistant that asks the user when confidence is low. https://docs.typesafe.ai/patterns/confidence-routing.md , https://docs.typesafe.ai/cookbooks/pydantic_ai_banking_assistant.md
- **Limit:** in the function-calling cookbook, only fixed-option arguments are filled. "Free text, numbers and dates work the same way: no question, and the function's default stands." https://docs.typesafe.ai/cookbooks/function_calling.md . So Jev picks the route but cannot extract "6pm" or "take the washing in".
- **Cost:** $0.042 per Mtok input, output free. A 300-token routing request is about $0.0000126. No free tier listed. https://docs.typesafe.ai/models.md
- **Latency:** not published. A demo implies well under 30 ms per request on average (1,000 sequential requests take "more than 30 seconds"). https://docs.typesafe.ai/demos/airbnb-listing-search.md (**unverified** as a latency figure)
- OpenRouter lists `typesafe/jev-router` with variable price; undocumented. https://openrouter.ai/api/v1/models

**Cheap LLM tool-call router** (OpenRouter prices fetched 2026-12-30 from `https://openrouter.ai/api/v1/models`):

| Model | Input $/M | Output $/M | Native web search |
|---|---|---|---|
| anthropic/claude-haiku-5.5 | 0.10 | 0.50 | $0.01 per search |
| deepseek/deepseek-v4.1-flash | 0.05 | 0.24 | none |
| openai/gpt-5-nano | 0.05 | 0.40 | none |
| google/gemini-3.1-flash-lite | 0.25 | 1.50 | $0.014 per search |

One Haiku 5.5 call with 1,500 input tokens (tools) and 100 output is about $0.0002 and returns route plus arguments in one go.

**Verdict.** On the Shortcut path, a single LLM tool call does routing and extraction together for about $0.0002. Jev in front saves money only on requests that need no LLM at all (simple home actions with fixed options, like "lights off"). Reasonable design if you want Jev in the loop: Jev Choice first; if route is `home_action` with confidence over a threshold and the action is a fixed option, execute directly; otherwise pass to the LLM. On the Claude app path, Claude routes and Jev is not needed.

## 7. Agentic tasks and web search cost

**Claude Code headless on a subscription.** OAuth sign-in is "intended exclusively for purchasers of Claude Free, Pro, Max, Ultra, Team, and Enterprise subscription plans" for "ordinary use of Claude Code". The restriction is on third-party developers routing other users' requests through plan credentials; it "does not... prevent an end user from signing in to the unmodified Claude Code binary with their own Claude subscription". Limits "assume ordinary, individual usage of Claude Code and the Agent SDK." https://code.claude.com/docs/en/legal-and-compliance . So `claude -p` jobs triggered by your own voice requests on your own Pro plan look fine. Use the Agent SDK only with an API key. Free plan has no Claude Code. https://claude.com/pricing

**Search options per question:**

| Path | Price | Per question (est.) | Notes |
|---|---|---|---|
| Claude app web search | In plan | £0 | Counts toward usage limits |
| Haiku 5.5 + native web search (OpenRouter) | $0.01/search + tokens | about $0.011 | From models API |
| Perplexity Sonar (OpenRouter) | $1/M in, $1/M out, $0.005/search | about $0.0055 | One call, answer with citations |
| OpenRouter web plugin, Exa Auto | $0.007/request (up to 10 results) + model | about $0.0075 | https://openrouter.ai/docs/guides/features/plugins/web-search |
| OpenRouter web plugin, Parallel Turbo/Fast | $0.001/request + model | about $0.0015 | Same source; quality untested |
| Tavily + Haiku 5.5 | 1,000 credits/month free, no card; then $0.008/credit | about $0.0005 | https://www.tavily.com/pricing |
| Brave Search API + Haiku 5.5 | $5 free credit/month (about 1,000 searches), card required; $5/1k after | about $0.0005 | https://api-dashboard.search.brave.com/app/plans |
| Perplexity Search API (raw results) | $5/1k, Fast $1/1k | $0.001 to $0.005 + model | https://docs.perplexity.ai/getting-started/pricing |
| SearXNG self-hosted + Haiku 5.5 | Free | about $0.0005 | Metasearch scrapes engines; may hit captchas or blocks (**unverified**) |
| Claude Code `-p` with web search | Pro plan, or about $0.004+ via OpenRouter | n/a | Use for multi-step research, not quick questions |

At 150 questions a month: Sonar about $0.83; Haiku + Tavily about $0.08; Haiku + Parallel Turbo about $0.23.

**Recommendation.** By voice from the phone, ask the Claude app; search is free in plan. For the Echo or Shortcut path, give the agent a `web_search` tool backed by Tavily free tier, with Parallel Turbo through OpenRouter as fallback. Send anything multi-step ("research X and write a note") to a `claude -p` job and push the result to the phone.

## Open questions / unverified

- Do custom (not built-in) connectors work in Claude voice mode, and on the Free plan's single tool slot? Test first; decides front end.
- Can "Ask Claude" from Siri/Shortcuts call connectors?
- Does the user already pay for Claude Pro?
- ChatGPT Plus eligibility for custom MCP servers as of Dec 2026.
- Real latency of Claude voice mode with a tool call through Funnel.
- FastMCP proxy/mount of HA's MCP server and bearer auth in the current FastMCP release.
- Jev routing accuracy on short spoken commands; real token count per request.
- SearXNG reliability without captchas; Parallel Turbo answer quality.
- HA Local To-do and Android TV Remote docs not re-fetched here.
- Echo Dot 3 firmware version on the device before it auto-updates.
- APScheduler 4.x stability.
