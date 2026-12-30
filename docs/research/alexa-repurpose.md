# Repurposing an old Amazon Echo as the room voice interface

Researched 2026-12-30. Echo model unknown, so first job: check the model number on the base (e.g. RS03QR, D9N29T, XC56PY) or in the Alexa app under Device settings > About.

## Summary

1. **Custom firmware: now realistic, but only on some models.** Two active 2026 projects, [echo-dot-assist](https://github.com/Gamer92000/echo-dot-assist) and [EchoMuse](https://raw.githubusercontent.com/wilbowes/EchoMuse/main/README.md), remove Alexa and turn the Echo into a Home Assistant (HA) Assist voice satellite that HA sees as an ESPHome device. Easiest: Echo Dot 2nd gen (RS03QR), which unlocks over micro-USB with no soldering. Dot 3 (D9N29T), Echo 2nd gen, Dot 4 and Echo 4 need the case opened and wires soldered to pads. Dot 3 C78MP8 and Dot 3 with clock are not supported. Both projects warn of brick risk and call themselves young or "unaudited". Needs HA.
2. **Stock firmware plus a custom skill: works, with limits.** Own HTTPS endpoint on port 443 is allowed, no Lambda needed. Free text via `AMAZON.SearchQuery` (en-GB supported) but needs a carrier phrase and an invocation ("Alexa, ask house to ..."). Hard ~8 second response limit, progressive responses do not extend it. Development-mode skill works on your own Echo with no certification. Cost £0.
3. **HA routes:** core HA "Alexa Devices" integration (since 2025.6) lets HA make the Echo speak, send text commands "as if spoken", and see voice events. Alexa Media Player (HACS) is very active (release 5.27.2 on 2026-12-25) but has a history of login breakage. Alexa Smart Home skill is free if self-built (Lambda + public HTTPS) or £6.50/month via HA Cloud. Smart Home skill gives fixed device commands only, no free text.
4. **Bluetooth speaker for the Pi:** possible in principle, but one 2025 report of Pi > Echo pairing giving no sound; Bluetooth adds ~200 ms. Wake word behaviour while paired is unverified. Aux: Dot 3 and Dot 4 have 3.5 mm out only; Echo 3rd/4th gen have in and out; Dot 5 has none.
5. **Privacy:** confirmed. "Do Not Send Voice Recordings" ended 28 March 2025. Was US-only, English-only, Dot 4 / Show 10 / Show 15 only, so it never applied to a UK device anyway.
6. **Recommendation:** if the Echo is a Dot 2nd gen, flash it with echo-dot-assist or EchoMuse and point HA Assist at an OpenRouter-backed conversation agent. If it is an unsupported model, use a custom skill ("Alexa, ask house ...") plus the HA Alexa Devices integration for spoken output. Buy an HA Voice Preview Edition only if the unlock fails or the model is unsupported and the "ask house" phrasing is too clunky.

## 1. Custom firmware / jailbreak

### Current projects (2026)

[echo-dot-assist](https://github.com/Gamer92000/echo-dot-assist) support table (tested means one device tried):

| Model | Code | Year | Connection | Status |
|---|---|---|---|---|
| Echo Dot 2nd gen | RS03QR | 2016 | Micro-USB, no soldering | Tested |
| Echo Dot 3rd gen | D9N29T | 2018 | Open case, wires on test pads, Fire OS 6574.1 only | Tested |
| Echo 2nd gen | XC56PY | 2017 | Open case, solder USB to amp board | Tested |
| Echo Dot 4th gen | B7W64E | 2020 | Open case, solder USB to test pads | Tested |
| Echo 4th gen | L4S3RE | 2020 | Open case, solder USB to test pads | Tested |
| Echo Dot 5th gen (and with clock) | C2N6L4 / C4E8S3 | 2022 | Solder to test pads | Works, manual install only |
| Echo Input | C1125P | 2018 | Micro-USB, no speaker | Tested |
| Echo Dot 3rd gen (later) | C78MP8 | 2019-20 | | Not supported |
| Echo Dot 3rd gen with clock | 36EBT3 | | | Not supported |

Also covers several Echo Show models. Requirements from the same README: Linux PC (not macOS, VM or WSL; a live USB works), HA 2026.8 or later with a working Assist pipeline, WPA2 Wi-Fi, keep the Echo from updating because "older firmware is more likely to unlock". The unlock itself follows R0rt1z2's per-model XDA threads; the author describes the project as "Vibecoded, unaudited, your risk".

[EchoMuse](https://raw.githubusercontent.com/wilbowes/EchoMuse/main/README.md) supports Dot 2nd gen, Echo 2nd gen and Dot 3 D9N29T. Replaces Fire OS with its own Linux ("emOS"), on-device wake word, barge-in, music ducking, timers, announcements, multi-Echo arbitration, custom wake words, Bluetooth proxy, OTA updates with rollback. Runs a controller as an HA app or in a container. Setup wizard in Chrome/Edge. "EchoMuse is young and actively developed." A failed unlock can soft-brick and EchoMuse cannot recover it; keep the backup file to restore Amazon's software.

[Hackaday, 31 Oct 2026](https://hackaday.com/2026-10-31/rooting-an-amazon-echo-dot/) covers a Dot 3 conversion: local Whisper on the HA box was so slow the author switched to Speech-to-Phrase. That is an HA speech-to-text (STT) choice, not an Echo limit.

### Older work

- Echo 1st gen (2015/2016): root via 18 debug pads under the rubber base and boot from an SD card wired to them; pads disabled on 2017 units ([WithSecure/MWR advisory](https://labs.withsecure.com/advisories/amazon-echo-rooting)). Security research only, no voice-assistant firmware found for this model.
- Dot 2nd gen tethered root via a bootrom exploit, amonet ported from Fire tablets ([EchoCLI](https://github.com/Dragon863/EchoCLI), [Hackaday 2023](https://hackaday.com/2023/07/22/root-on-an-amazon-echo-dot)).

### Verdict

Realistic for a hobbyist on a Dot 2nd gen (USB only). Moderate on Dot 3 D9N29T / Echo 2 / Dot 4 / Echo 4 (fine soldering). Not possible on Dot 3 C78MP8 or Echo 1st gen (no project). Needs a Linux machine (a live USB is fine) and HA. Speech-to-text still has to come from somewhere: local Whisper on a Pi is slow, HA Cloud STT is paid. Pick a cloud STT within budget (not researched here).

## 2. Stock firmware, custom skill to own backend

- **Own endpoint, no Lambda needed.** Must accept requests on port 443, domain in cert SANs, self-signed allowed "only for testing", must verify Alexa request signatures and reject requests older than 150 s ([host as web service](https://developer.amazon.com/en-US/docs/alexa/custom-skills/host-a-custom-skill-as-a-web-service.html)). The ASK SDKs (Node, Python, Java) do signature checks for you. A Pi behind a tunnel with a public CA cert should satisfy this (unverified in practice).
- **Lambda alternative:** free tier "one million requests and 400,000 GB-seconds per month" ([Lambda pricing](https://aws.amazon.com/lambda/pricing/)).
- **Alexa-hosted skills are going away:** cannot create new ones from 8 Dec 2026, existing ones must migrate to self-hosting by March 2027 ([deprecated features](https://developer.amazon.com/en-US/docs/alexa/ask-overviews/deprecated-features.html)). So self-host or Lambda.
- **Free text:** `AMAZON.SearchQuery` slot, English (UK) supported. "Each sample utterance must include a carrier phrase", max one per intent, cannot combine with other slots ([slot type reference](https://developer.amazon.com/en-US/docs/alexa/custom-skills/slot-type-reference.html)). So utterances look like "Alexa, ask house to {query}" or "Alexa, tell house {query}"; a bare "Alexa, {anything}" cannot be captured.
- **Time limit:** about 8 seconds for the full response; progressive responses do not extend it ([Amazon blog](https://developer.amazon.com/en-US/blogs/alexa/alexa-skills-kit/2019/10/tips-for-developing-high-performance-alexa-skills1), [smart home troubleshooting](https://developer.amazon.com/en-US/docs/alexa/smarthome/troubleshooting-guide.html)). Progressive responses: up to 5, max 600 chars, only played if they arrive before the final response ([progressive response](https://developer.amazon.com/en-US/docs/alexa/custom-skills/send-the-user-a-progressive-response.html)). For slow LLM calls, reply "working on it" and deliver the answer later via the HA Alexa Devices Speak entity (section 3).
- **No certification for personal use:** a development-stage skill works on Echos registered to the developer account email; enable it from the Dev card in the Alexa app ([test your skill](https://developer.amazon.com/en-US/docs/alexa/test/test-your-skill-overview.html)).
- **Cost:** developer account free, self-hosted endpoint free.

### Alexa+ and legacy skills

- Alexa+ launched in the UK 19 March 2026, free with Prime ([About Amazon UK](https://www.aboutamazon.co.uk/news/devices/introducing-alexa-in-the-uk-the-next-generation-of-alexa), [TechCrunch](https://techcrunch.com/2026/03/19/amazon-brings-alexa-to-the-uk)).
- Amazon: existing skills "remain available to customers on the original Alexa experience" and developers can still create new ones there ([Alexa+ SDK blog](https://developer.amazon.com/en-US/blogs/alexa/alexa-skills-kit/2025/02/new-alexa-announce-blog)). A third-party note says skills may break on Alexa+-enabled devices ([aiir support](https://support.aiir.com/article/1513-alexa-plus), unofficial).
- Amazon UK lists Echo 1st gen, Echo 2nd gen, Echo Plus 1st gen, Show 1st/2nd gen, Spot 1st gen as never compatible with Alexa+; they "continue with the original Alexa experience" ([Amazon UK help](https://digprjsurvey.amazon.co.uk/csad/help/node/TNchvgYCsQJ0gCzV4M)). For this project that is good: an old Echo stays on classic Alexa where custom skills still work. Dot 2nd gen and later are reported as Alexa+ capable ([Tom's Guide](https://www.tomsguide.com/home/smart-home/alexa-plus-supported-devices)); opting out of Alexa+ keeps classic behaviour (unverified).

## 3. Home Assistant routes

- **Alexa Devices (core HA, since 2025.6)** ([docs](https://www.home-assistant.io/integrations/alexa_devices/)): Speak and Announce notify entities (TTS on the Echo), "send a text command as if spoken", alarm/timer/reminder sensors, per-device event entity for voice interactions (build a "last called" template sensor from it). Needs Amazon email, password and an authenticator-app code (no SMS). Rate limiting delays multi-device notifications. Region support not stated; UK not mentioned (unverified).
- **Alexa Media Player (HACS)**: very active, release v5.27.2 on 2026-12-25, repo pushed 2026-12-29, open issues on timers, routines and hourly 401s ([GitHub](https://github.com/alandtse/alexa_media_player)). History of login breakage tied to Amazon changes, e.g. Nov 2025 fixed in 5.8.0 ([HA forum](https://community.home-assistant.io/t/alexa-media-player-integration-issues/951717)), announcements broken after HA 2026.7.4 ([HA forum](https://community.home-assistant.io/t/alexa-announcements-broken-after-2026-7-4/1019791)). Prefer core Alexa Devices first; use AMP only if a feature is missing.
- **Alexa Smart Home skill** ([docs](https://www.home-assistant.io/integrations/alexa.smart_home/)): manual is free (AWS Lambda in EU Ireland for en-GB, HA reachable from the internet, no self-signed certs). HA Cloud (now "Link") is £6.50/month ([Nabu Casa](https://www.nabucasa.com/pricing/)), over budget. Gives "Alexa, turn off the light" style control of exposed entities only, no free text to an LLM.

## 4. Echo as a Bluetooth speaker or via aux

- Pi to Echo pairing: one Aug 2025 report of a Pi 3B paired with an Echo Plus but no sound, and normal Echo audio blocked ([debian-user](https://lists.debian.org/debian-user/2025/08/msg00955.html)). BlueALSA calls Bluetooth audio "high-latency", ~200 ms target ([bluez-alsa wiki](https://github.com/arkq/bluez-alsa/wiki/ALSA-devices-with-bluealsa%E2%80%90aplay)). Whether the Echo keeps listening for "Alexa" while it is a Bluetooth sink: no primary source found.
- 3.5 mm: Echo 3rd/4th gen and Echo Plus 2nd gen have in and out; Dot 3rd/4th gen out only; Dot 5th gen none ([Android Authority](https://androidauthority.com/amazon-echo-alexa-aux-input-voice-controls-3719987), [Amazon UK Dot 3 compliance](https://digprjsurvey.amazon.co.uk/csad/help/node/GDXJ4LXEEA4QNDXF)). Oct 2026: Amazon disabled voice control of line-in on Echo 3/4, Plus 2, Studio 1; the physical line-in still works when set in the app ([Engadget](https://engadget.com/2300219/amazon-made-alexa-devices-aux-port-less-useful)).
- Verdict: poor option. Output only, no mic path to the Pi, flaky pairing. The Alexa Devices Speak entity is a better way to get speech out of the Echo.

## 5. Privacy

Confirmed: Amazon ended "Do Not Send Voice Recordings" on 28 March 2025, citing Alexa+ needing cloud processing. Users moved to "Don't save recordings" (sent, processed, deleted; Voice ID then disabled). It was opt-in, US English only, on Dot 4, Show 10, Show 15; under 0.03% used it ([TechCrunch](https://techcrunch.com/2025/03/15/amazons-echo-will-send-all-voice-recordings-to-the-cloud-starting-march-28), [NPR](https://www.npr.org/2025/03/23/nx-s1-5333729/amazon-smart-speakers-disable-a-privacy-setting-that-allowed-local-storage-of-voice-recordings)). On stock firmware every request goes to Amazon. Custom firmware removes Amazon entirely.

## 6. Verdict table

| Option | Upfront | Running | Effort | Latency | Free text to LLM | Notes |
|---|---|---|---|---|---|---|
| A. Flash Echo (echo-dot-assist / EchoMuse) + HA Assist + OpenRouter agent | £0 | STT cost (cloud) | Low on Dot 2; medium-high with soldering | STT + LLM, no 8 s cap | Yes, natural, own wake word | Brick risk, needs HA and supported model |
| B. Stock Echo + custom skill to Pi endpoint | £0 | £0 | Medium (skill model, signature checks, public HTTPS) | Amazon STT fast; 8 s hard cap | Yes, but "Alexa, ask house to ..." | Amazon hears everything; future of classic skills uncertain |
| C. B + HA Alexa Devices for spoken output | £0 | £0 | Medium | Can answer later, beats 8 s cap | Yes | Unofficial Amazon login, may break |
| D. Smart Home skill (manual) | £0 | £0 | Medium | Fast | No, fixed commands | HA Cloud version £6.50/mo, over budget |
| E. Echo as Bluetooth/aux speaker | £0 | £0 | Low | +~200 ms | No mic path | Flaky; not worth it |
| HA Voice Preview Edition | ~£50 (unverified UK price) | STT cost | Low | STT + LLM | Yes | Official, supported, no Amazon |
| iPhone Shortcut ("Hey Siri, ask house") | £0 | £0 | Low | Siri STT + HTTP call | Yes (dictated text) | Not a room device, phone must be near |

Recommendation: identify the model. Dot 2nd gen: do A. Dot 3 D9N29T / Echo 2 / Dot 4 / Echo 4: A if comfortable soldering, otherwise B+C. Unsupported model: B+C, with an iPhone Shortcut as fallback. Buy the Voice PE only if A is not possible and the "ask house" phrasing is unacceptable.

## Open questions / unverified

- Echo model and firmware version (decides everything above). Do not let it update before attempting an unlock.
- Cloud STT for HA Assist within £2/month (e.g. Groq or OpenAI Whisper via a custom integration): cost and latency not researched.
- Whether Alexa accepts a Cloudflare Tunnel (or similar) endpoint certificate without issues: likely, untested.
- Whether a dev-mode custom skill works on an Echo with Alexa+ enabled, and whether opting out of Alexa+ restores classic behaviour.
- Alexa Devices integration with amazon.co.uk accounts: docs silent.
- Echo wake word behaviour while used as a Bluetooth sink.
- HA Voice Preview Edition current UK price.
- echo-dot-assist and EchoMuse: firmware versions that still unlock are not tracked by either project.
