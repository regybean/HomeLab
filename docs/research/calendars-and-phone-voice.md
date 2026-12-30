# Calendars, phone voice trigger, remote access, weather

Researched 2026-12-30. Each claim has a source. Anything not checked against a primary source is marked **unverified**.

## Summary

- **TimeTree has no public API.** It closed its developer API on 22 Dec 2023. TimeTree announced on 18 Dec 2026 an official MCP connector for AI agents, beta due early 2027. Until it ships, the only option is the unofficial `TimeTree-Exporter`, which uses your login or a session cookie against reverse-engineered web APIs. That carries ToS and breakage risk, and TimeTree has said it does not support unofficial AI tools. Best plan: use the exporter for a read-only `.ics` on a schedule now, then switch to the official MCP when it lands.
- **iCloud Calendar works over CalDAV** at `caldav.icloud.com` with an app-specific password (needs 2FA, max 25). Python `caldav` has an `icloud` profile, but iCloud support is only partly tested: basic events work, recurring events and tasks are weak. `tsdav` documents iCloud only for contacts, so iCloud calendar use there is unverified.
- **Apple Reminders cannot be read from a Linux Pi.** Upgraded Reminders (iOS 13 and later) moved off CalDAV, and Apple offers no other API. Workaround: an iOS Shortcut runs Find Reminders, then posts JSON to the Pi with Get Contents of URL, triggered by a time-of-day automation that can run without asking.
- **The iPhone 15 (standard) has no Action button.** Apple's list starts at the 15 Pro. Voice triggers that do work: Siri phrase (shortcut name), Back Tap, Control Centre and Lock Screen controls (iOS 18), and Home Screen widget.
- **Two voice paths:**
  - (a) A Shortcut does Dictate Text, then Get Contents of URL to the Pi, then Speak Text. Full control, but it costs OpenRouter tokens.
  - (b) The Claude iOS app. It has an "Ask Claude" Siri/Shortcuts intent, plus voice mode that can use connected tools. Custom remote MCP connectors work on mobile, but Anthropic's cloud must be able to reach the server over public HTTPS on port 443, and the Free plan allows only one custom connector. Whether the "Ask Claude" intent can call connectors is not documented.
- **Getting from the phone to the Pi:**
  - Phone to Pi only: Tailscale Personal is free (6 users, unlimited devices).
  - Claude cloud connectors: need a public URL. Tailscale Funnel (free, beta, ports 443/8443/10000) or Cloudflare Tunnel (free Zero Trust up to 50 users, but needs a domain on Cloudflare). Quick tunnels do not support SSE and their URL is random, so they are not suitable.
- **Weather:**
  - Open-Meteo: free for personal home automation, 10,000 calls a day, includes the Met Office UKV 2 km model (2-day range, hourly updates), CC-BY 4.0. No key needed (**unverified**).
  - Met Office DataHub Global Spot: free at 360 calls a day.
  - Either is £0.

## 1. TimeTree

**Public API is gone.**
- `developers.timetreeapp.com` now redirects to a notice. It says the Connect App (API function) ended on 22 Dec 2023. Apps built by developers and Google Home stopped working. Alexa kept working, and so did importing external calendars into TimeTree. https://timetreeapp.com/intl/newsroom/2023-12-14/connect-app-api-202312

**Official MCP coming.**
- Announced 18 Dec 2026 as a beta for early 2027. https://www.watch.impress.co.jp/docs/news/2166624.html
  - AI agents can read calendars and create, change, or delete events.
  - Connection is via MCP. No password sharing, and access can be revoked.
  - Free during the beta.
  - At launch it only works with AI agents TimeTree has confirmed. The list has not been published.
  - The AI can see every calendar you belong to, including other members' events.
  - TimeTree says it does not support unofficial tools that connect AI to TimeTree.

**Unofficial exporter (`eoleedi/TimeTree-Exporter`).** https://github.com/eoleedi/TimeTree-Exporter
- Auth is either email and password (env `TIMETREE_EMAIL` / `TIMETREE_PASSWORD`) or a `_session_id` browser cookie for Apple, Google, or LINE logins. The README warns the cookie gives full account access.
- It scrapes "unofficial, reverse-engineered TimeTree web APIs". The README warns it may break without notice and that heavy use may cause rate limits or blocks.
- Output is an RFC 5545 `.ics` file, with options to split by label and include comments or images.
- Not affiliated with TimeTree. Actively maintained (262 commits, release-please).

**ICS subscribe/export.**
- TimeTree imports external calendars: https://timetreeapp.com/intl/newsroom/2023-12-14/connect-app-api-202312
- No native ICS export or subscribe URL was found (**unverified**).

**Recommendation.**
1. Run the exporter on the Pi a few times a day, using a dedicated account where possible.
2. Serve the `.ics` file to the dashboard as read-only.
3. Write new events to iCloud, not TimeTree.
4. Switch to the official MCP when it ships, if Claude is on the supported list.

## 2. Apple iCloud calendar and Reminders

**App-specific passwords.** https://support.apple.com/en-gb/102654
- Require 2FA.
- Generated at account.apple.com under Sign-In and Security.
- Up to 25 active at once.
- Changing your main Apple Account password revokes all of them.

**CalDAV endpoint and Python `caldav`.**
- Endpoint is `https://caldav.icloud.com/`.
- `caldav` 3.x needs Python 3.10 or later. It has a named `icloud` compatibility profile (`get_davclient(features="icloud", ...)`). https://caldav.readthedocs.io/latest/about.html , https://caldav.readthedocs.io/latest/v3-migration.html
- The docs say iCloud has not been tested for a while because the maintainer has no account.
- Known gaps: no freebusy, tasks, or journals. Recurring events are broken or missing. Basic events work.
- Treat read and write of simple events as workable, and test recurring events yourself.

**Node `tsdav`.**
- The README shows iCloud only for CardDAV (`contacts.icloud.com`, Basic auth, app-specific password).
- Calendar read is documented with a Google example. https://github.com/natelindev/tsdav
- iCloud calendar read and write with tsdav is **unverified**.

**Reminders.**
- Upgraded iCloud Reminders use a separate store and no longer appear over CalDAV. The two stores do not sync, and the upgrade cannot be undone. https://www.busymac.com/docs/faqs/112990-reminders-in-ios-13-and-macos-catalina-drops-support-for-caldav
- So CalDAV VTODO access to current Reminders is dead.
- Apple publishes no Reminders web API (**unverified**, none found).

**Reminders workaround via Shortcuts.**
- Find Reminders is a built-in Find action. https://support.apple.com/guide/shortcuts/apd3c845e881/ios
- Get Contents of URL can make API requests with a chosen method and JSON. https://support.apple.com/guide/shortcuts/apd58d46713f/ios
- Personal automations can be set to Run Immediately (iOS 17 and later). They always post a notification when they run. https://support.apple.com/guide/shortcuts/apd690170742/ios , https://matthewcassinelli.com/automations-run-immediately-shortcuts-notifications/
- Pattern: a time-of-day automation every N hours runs Find Reminders, turns the result into JSON, and POSTs it to the Pi.
- Writes can go the other way: the Pi returns a list and the Shortcut runs Add New Reminder.

## 3. iPhone 15 voice trigger

**Action button.**
- Not on the iPhone 15 or 15 Plus. Apple's list covers 15 Pro, 15 Pro Max, the 16 family, 16e, the 17 family, and Air. https://support.apple.com/en-bh/guide/iphone/aside/iph44c8b4227/26/ios/26

**Triggers available on iPhone 15.**

| Trigger | Notes | Source |
|---|---|---|
| Siri phrase | Say the shortcut name; Speak Text uses the Siri voice when run via Siri (community report) | https://support.apple.com/en-gb/guide/shortcuts/apd06a9201d4/ios , https://forums.macrumors.com/threads/shortcuts-help-discussion.2138854/page-2 |
| Back Tap | iPhone 8 and later, double or triple tap, Settings > Accessibility > Touch > Back Tap | https://support.apple.com/guide/shortcuts/apd897693606/ios |
| Control Centre control | Add a Control > Shortcut | https://support.apple.com/en-gb/guide/shortcuts/apd06a9201d4/ios |
| Lock Screen control | iOS 18 lets you replace torch/camera with other controls (third-party source) | https://9to5mac.com/2024/06/26/change-lock-screen-controls-on-iphone-how-to/ |
| Home Screen widget | Shortcuts widget | https://support.apple.com/en-gb/guide/shortcuts/apd06a9201d4/ios |

**Path A: your own Shortcut to the Pi.**
- Dictate Text, then Get Contents of URL (POST JSON to the Pi over Tailscale), then Speak Text with the reply.
- Gives you full control and any model through OpenRouter, but each request costs tokens.
- Community-reported issues:
  - Speak Text can show a popup when the phone is unlocked. Fix: add "Dismiss Siri and Continue". https://discussions.apple.com/thread/256072200
  - Long replies were cut off in iOS 18.4. https://origin-discussions2-us-dr-prz.apple.com/thread/256030381
- Keep replies short.

**Path B: the official Claude iOS app.** https://support.claude.com/en/articles/10263469-use-claude-app-intents-shortcuts-and-widgets-on-ios.md
- iOS 18 or later.
- "Ask Claude" works from Siri, Spotlight, Share, and Shortcuts, and can be chained.
- It uses the app's default model and counts toward your usage limit.
- The widget has new chat, dictation, and photo buttons. There is also an "Analyze Photo" control.
- The help page does not say whether the intent can use connectors (**unverified**).

**Voice mode.** https://support.claude.com/en/articles/11101966-use-voice-mode , https://claude.com/blog/think-through-hard-problems-in-voice-mode
- All plans, hands-free by default.
- Can use connected tools and asks permission first.
- Free plan gets one connected tool and Haiku.

**Custom remote MCP connectors.** https://support.claude.com/en/articles/11175166-get-started-with-custom-connectors-using-remote-mcp
- Available on all plans; Free is limited to one custom connector.
- Work in every Claude client, including mobile.
- Anthropic's cloud connects to the server, not your phone, so it must be reachable on public HTTPS port 443.
- Auth can be OAuth, API key or bearer, or none.
- Older guidance said new connectors must be added on web or desktop, then they sync to mobile: https://dev.to/zhizhiarv/how-to-set-up-remote-mcp-on-claude-iosandroid-mobile-apps-3ce3 (third-party).
- Whether custom (not built-in) connectors work in voice mode is not stated (**unverified**).

**Speaking the reply.**
- Speak Text plays through the phone or a connected Bluetooth or AirPlay output (**unverified**, standard iOS audio routing).
- To use a speaker in the room, have the Pi speak the reply instead: the webhook returns text and also plays TTS on a Pi speaker. That needs a TTS service; cost not researched.
- Claude voice mode audio routing is not covered in Anthropic docs.

## 4. Phone to Pi from outside home

**Tailscale Personal.** https://tailscale.com/pricing
- $0, non-commercial.
- Up to 6 users, unlimited user devices, 50 tagged resources, 3 ACL groups.
- iPhone and Pi join the tailnet, so a Shortcut can call `https://pi.<tailnet>.ts.net` with no public exposure.

**Tailscale Funnel.** https://tailscale.com/kb/1223/funnel
- Beta, all plans.
- Exposes a node publicly on `*.ts.net` ports 443, 8443, or 10000, TLS only.
- Bandwidth limits are not published.
- Needs MagicDNS, HTTPS certs, and a `funnel` node attribute.
- This is the free way to give Claude's cloud connector a public URL.

**Cloudflare Tunnel.** https://www.cloudflare.com/plans/zero-trust-services/ , https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/get-started/create-remote-tunnel/
- Zero Trust free plan: $0, 50 users, includes tunnels and Access.
- Publishing a hostname requires a domain added to Cloudflare. Domain cost is roughly £8 to £10 a year (**unverified**).

**Cloudflare quick tunnels.** https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/do-more-with-tunnels/trycloudflare/
- No account needed, random URL, no uptime guarantee, 200 in-flight requests.
- No SSE, so not suitable for MCP.

**Suggested setup.**
- Tailscale for phone to Pi.
- Funnel only for the MCP endpoint, if using Claude app connectors, protected by OAuth or a bearer token.
- Both are £0.

## 5. Weather

**Open-Meteo.** https://open-meteo.com/en/terms , https://open-meteo.com/en/docs/ukmo-api
- Free for non-commercial use, which explicitly includes personal home automation.
- Limits: 600 calls a minute, 5,000 an hour, 10,000 a day, 300,000 a month.
- CC-BY 4.0.
- Includes the UKMO UKV model: 2 km, hourly, 2-day range, updated hourly.

**Met Office Weather DataHub.** https://datahub.metoffice.gov.uk/pricing/site-specific
- Global Spot free plan: 360 calls a day, with hourly, three-hourly, and daily APIs.
- Blended probabilistic free plan: 55 calls a day.
- Paid plans start at £9 a month.
- The old DataPoint service was retired in 2025. https://www.metoffice.gov.uk/services/data/datapoint/datapoint-retirement-faqs

**Pick.**
- Open-Meteo is simpler and gives the UK model plus longer-range global models in one call.
- A dashboard refreshing every 15 minutes uses 96 calls a day, within either free tier.

## Open questions / unverified

- Which AI agents TimeTree's MCP beta will support, and the exact launch date.
- Whether TimeTree offers any native ICS export or subscribe URL.
- Whether `tsdav` works for iCloud calendar read and write.
- Python `caldav` iCloud recurring-event behaviour. Check `compatibility_hints.py` and issue #3.
- Whether Claude's "Ask Claude" intent and voice mode can call custom remote MCP connectors.
- Claude app plan: Free (1 connector, Haiku) or Pro? This decides path B.
- Tailscale Funnel bandwidth caps (not published).
- Whether Open-Meteo needs no API key on the free tier (believed so, not checked).
- Speak Text and voice mode audio routing to AirPlay or Bluetooth speakers.
- TTS options and cost for a Pi room speaker.
