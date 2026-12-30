# Hardware research

Researched 2026-12-30. Prices change often (Raspberry Pi raised prices three times in 2026), so treat them as snapshots.

## Summary

- **Google TV control:** use the Android TV Remote protocol v2 (Home Assistant `androidtv_remote` integration, or the `androidtvremote2` Python library). It needs no ADB or developer mode and can power on/off, send keys and open apps by deep link. Add the ADB integration only if you need shell commands or better state detection.
- **Google TV debloat:** no authoritative safe list exists. Disable (not uninstall) a few packages at a time with `pm disable-user --user 0`, save `pm list packages -d` first, and install Projectivy before touching the stock launcher. A 2025 Google TV update reportedly broke Projectivy's home button override.
- **Laptop:** if "remapping" means keys, use keyd (system-wide, works in console, X and Wayland). If it means reusing the laptop as the hub, it works (Home Assistant Container with podman, logind `HandleLidSwitch=ignore`), but idle draw is roughly 3.5 to 20 W against about 3 W for a Pi, and the Container install has no add-ons.
- **Dashboard:** cheapest robust option is Raspberry Pi OS + labwc + Chromium `--kiosk` showing either a Home Assistant dashboard or a small custom page. MagicMirror² is the ready-made alternative. DAKboard free tier is 1 predefined screen and 2 calendars; paid is $5 to $10/month, over budget.
- **Screen on/off:** most PC monitors do not support HDMI-CEC, so plan on `wlr-randr --output HDMI-A-1 --off/--on` (Wayland) triggered by a presence sensor. CEC only helps if the monitor supports it.
- **Pi choice:** Pi 5 (4 GB) if buying; Pi 4 (2 GB+) is fine if you already own one. Home Assistant only suggests Pi 4 and Pi 5. Zero 2 W is only good as a voice satellite. Identify yours with `cat /proc/device-tree/model`.
- **Running cost:** at 32.69p/kWh (Jan to Mar 2027 cap), a Pi at 3 W costs about £0.71/month. A monitor left on 24/7 would blow the £2 budget on its own, so screen scheduling is a requirement, not a nice-to-have.
- **Voice hardware:** Home Assistant Voice Preview Edition (about £46 to £60) is the best fit: on-device wake word, XMOS echo cancellation, 3.5 mm out. Alternatives: Anker PowerConf S330 USB speakerphone (£52 to £70) on the Pi, or ReSpeaker 2-Mics HAT v2.0 (the v1 does not work on Pi 5).
- **Speech-to-text cost:** Home Assistant Cloud is $6.50/month, over budget. Free local option on a Pi is Speech-to-Phrase (fixed command phrases only). Full Whisper wants an N100-class CPU.
- **PS5 + WiZ:** no native PS5 integration found. The link is most likely a WiZ HDMI Sync Box (HDMI 2.0, 4K60 max) or a manual scene. Home Assistant's PlayStation Network integration (since 2025.7) reports online status and the current game title every 30 s, which is enough for "gaming" activity logging.

## 1. Google TV: control and debloat

### Identify the device

- Chromecast with Google TV was discontinued; Google stopped selling it in Feb 2025 and the Google TV Streamer (Aug 2024, $100) replaced it. [T3](https://www.t3.com/tech/tvs/google-discontinues-one-of-its-most-popular-entertainment-devices), [TechCrunch](https://techcrunch.com/2024/08/06/chromecast-is-dead-meet-google-tv-streamer/)
- Settings > System > About shows the model. (Unverified UI path, common to Google TV.)

### Programmatic control (recommended path)

- Home Assistant `androidtv_remote` integration: media player with turn on/off, volume, current app name; `remote.send_command` for keys and text; open apps via `media_player.play_media` with `app`, `url` or `channel`. Deep links are the most reliable way to launch apps; launching by app ID often fails since a Play Store change. "Commands don't work on Netflix." No playback status. Requires the Android TV Remote Service (preinstalled on most devices, not Fire TV). Auto-discovered; pairing via code. [HA docs](https://www.home-assistant.io/integrations/androidtv_remote/)
- `androidtvremote2` (Python, Apache-2.0, by tronikos) is the library behind it. "It doesn't require ADB or enabling developer tools on the Android TV device." Sends key codes (TvKeys.txt), deep-link URLs and voice audio. [GitHub](https://github.com/tronikos/androidtvremote2), [PyPI](https://pypi.org/project/androidtvremote2/)
- Other implementations: Node/TypeScript [kud/androidtv-remote](https://github.com/kud/androidtv-remote), Go [drosoCode/atvremote](https://github.com/drosoCode/atvremote), CLI [gtv-remote](https://pypi.org/project/gtv-remote/).
- For an agent/MCP server: either call Home Assistant's API (simplest, one integration to maintain) or embed `androidtvremote2` directly.

### ADB (optional, more power)

- HA `androidtv` (ADB) integration adds `adb_command` (arbitrary shell), app launch/stop via `select_source`, and state detection from `audio_state`, `media_session_state`, `wake_lock_size`. Only one ADB client can connect at a time. Some TVs accept the first connection only over Wi-Fi. Newer devices that only offer "Wireless debugging" need switching to port 5555 with platform tools. [HA docs](https://www.home-assistant.io/integrations/androidtv/)
- Enabling: Settings > System > About > click "Android TV OS build" 7 times, then Developer options > USB debugging / Wireless debugging; pair with `adb pair <ip>:<port>` using the on-screen code. Users report wireless debugging cannot be enabled with Ethernet connected and pairing may not survive reboot on the Streamer. [allaboutchromecast (third party)](https://allaboutchromecast.com/using-adb-on-google-tv-streamer/amp/), [HA forum](https://community.home-assistant.io/t/android-debug-bridge-google-tv-streamer-not-working/955714), [Nest community](https://www.googlenestcommunity.com/t5/Streaming/Can-t-ADB-to-Streamer-with-Wired-Connection/m-p/740034)

### Debloat

- No authoritative package list found. Guides disagree on the launcher package (`com.google.android.apps.tv.launcherx` vs `com.google.android.tvlauncher`); check with `adb shell pm list packages` on your device. [Gadget Hacks](https://android.gadgethacks.com/how-to/best-google-tv-launcher-replacement-projectivy-setup-guide/), [Notebookcheck](https://www.notebookcheck.net/The-Google-TV-launcher-is-mess-of-adverts-but-this-replacement-is-a-clean-beautiful-ad-free-alternative.1018849.0.html)
- Safe process: record state first with `pm list packages -d --user 0` [hwbusters](https://hwbusters.com/software/ai-tv-debloating-tcl-98c7k-benchmarks/6/); install a backup launcher before disabling the stock one, or you get a black screen [debloat toolkit](https://github.com/seun-novodev/android-tv-debloat-toolkit), [tv.cobanov.dev](https://tv.cobanov.dev/en/); work in small batches of about 10 [tv.cobanov.dev](https://tv.cobanov.dev/en/).
- Prefer `pm disable-user --user 0 <pkg>` (undo with `pm enable`) over `pm uninstall -k --user 0 <pkg>` (undo with `cmd package install-existing <pkg>`). Re-enable uses the same command with `enable`. [Gadget Hacks](https://android.gadgethacks.com/how-to/best-google-tv-launcher-replacement-projectivy-setup-guide/)
- Do not disable: the Android TV Remote Service (breaks HA control and the phone app) [HA docs](https://www.home-assistant.io/integrations/androidtv_remote/); Cast receiver (`com.google.android.apps.mediashell`, unverified package name).

### Alternative launchers

- **Projectivy:** free, ad-free, by "Spocky". Home button override works through the Accessibility service; root needed to freeze the stock launcher. [Gadget Hacks](https://android.gadgethacks.com/how-to/best-google-tv-launcher-replacement-projectivy-setup-guide/), [APKMirror changelog](https://www.apkmirror.com/apk/spocky/projectivy-launcher-android-tv) A Google TV update reportedly blocked the override; ADB disabling the stock launcher is the fallback. [Android Authority (403 to fetch, headline only)](https://www.androidauthority.com/google-tv-update-blocks-projectivy-override-3649445)
- **FLauncher:** open source (GPL-3.0, Flutter), main repo on GitLab; needs a button mapper app to take over Home. Status unclear, possibly unmaintained; forks exist. [GitLab](https://gitlab.com/flauncher/flauncher), [osrosal fork](https://awesome.ecosyste.ms/projects/github.com%2Fosrosal%2Fflauncher), [XDA](https://www.xda-developers.com/flauncher-android-tv/)

### Risks

- OTA updates can change launcher behaviour (see Projectivy override). Whether OTAs re-enable disabled packages: unverified.
- Some devices cannot be turned back on through the remote protocol once off (Xiaomi example). [HA docs](https://www.home-assistant.io/integrations/androidtv_remote/)

## 2. Laptop

### Key remapping

- **keyd:** system-wide daemon using evdev/uinput; "works in a VT"; config `/etc/keyd/default.conf`; layers, tap/hold (`capslock = overload(control, esc)`); app-specific remaps for X, sway, GNOME Wayland (experimental). Simplest choice. [GitHub](https://github.com/rvaiya/keyd)
- **kanata:** cross-platform (Linux, macOS, Windows), Rust, `.kbd` config, layers, tap-hold, macros. Pick it if you want the same config on your Mac. [GitHub](https://github.com/jtroo/kanata)
- **xremap:** Rust, YAML config, X11 and Wayland; app-specific remaps on X11, wlroots, Hyprland, Niri; not native on GNOME/KDE Wayland. [GitHub](https://github.com/xremap/xremap)

### Laptop as the always-on hub

- Lid closed: set `HandleLidSwitch=ignore` (and `HandleLidSwitchExternalPower=ignore`, which is ignored unless set explicitly) in `/etc/systemd/logind.conf`. Default is `suspend`. [systemd docs](https://www.freedesktop.org/software/systemd/man/latest/logind.conf.html)
- Home Assistant Container: host networking, `/config` volume, image `ghcr.io/home-assistant/home-assistant:stable`. "Any OCI compatible runtime can be used", podman not named. "The Container installation type doesn't support apps" (no add-ons). Use a longer stop timeout (`--stop-timeout 60`). [HA docs](https://www.home-assistant.io/installation/alternative/)
- Power: measured idle varies widely, about 3.5 W (Dell Latitude 7390) to 15 W (2012 MacBook Pro), others report 20 W+. Measure yours with a plug meter. [dt.iki.fi](https://dt.iki.fi/power-compare-laptop-mitx), [AnandTech forum](https://forums.anandtech.com/threads/old-laptop-or-old-pc-as-server-vs-raspberry-pi.2419595)
- Pros: free, built-in battery acts as UPS, x86 can run Whisper if it is N100-class or better. Cons: power, heat with lid closed, keeping a battery at 100% for years (unverified wear risk).

## 3. Dashboard on the monitor

### Options

| Option | Cost | Notes |
|---|---|---|
| HA dashboard in Chromium kiosk | Free | One system to maintain; calendar, weather, todo cards built in |
| Custom web page in Chromium kiosk | Free | Full control; your MCP server can feed it |
| MagicMirror² | Free | Electron app; default modules include Calendar, Clock, Weather, Newsfeed, Compliments [docs](https://docs.magicmirror.builders/) |
| DAKboard | Free tier: 1 predefined screen, 2 calendars, weather, branding, 60 min calendar refresh. Essential $6/mo ($5 annual), Plus $10/mo ($8 annual) [pricing](https://dakboard.com/pricing) | Paid tiers over budget |

### Kiosk on Raspberry Pi OS

- Official tutorial: Raspberry Pi OS 64-bit, put `chromium --kiosk --noerrdialogs --disable-infobars --no-first-run ...` in `~/.config/labwc/autostart`. Needs Pi 3 or newer with 1 GB+. [raspberrypi.com](https://www.raspberrypi.com/tutorials/how-to-use-a-raspberry-pi-in-kiosk-mode/)
- labwc is the recommended compositor; Wayfire no longer updated. [raspberrypi.com news](https://www.raspberrypi.com/news/a-new-release-of-raspberry-pi-os/)
- Current Raspberry Pi OS is based on Debian Trixie (Bookworm is the previous release). [docs](https://www.raspberrypi.com/documentation/computers/os.html)
- Gotcha: Chromium keyring prompt at boot can block a headless kiosk. [linuxjunkies](https://linuxjunkies.org/guides/raspberry-pi-kiosk-mode)

### Turning the screen on and off

- **wlr-randr** (Wayland): `wlr-randr --output HDMI-A-1 --off` / `--on`. Run `wlr-randr` alone to find the output name (HDMI-A-1 vs HDMI-A-2 varies). [linuxjunkies](https://linuxjunkies.org/guides/raspberry-pi-kiosk-mode), [HA forum](https://community.home-assistant.io/t/kiosk-mode-dashboard-on-raspberry-pi-4-running-raspberry-pi-os/1003616) This only stops the signal; the monitor then goes to its own standby (draw depends on the monitor).
- **HDMI-CEC:** Pi HDMI supports CEC; `cec-ctl` from v4l-utils, e.g. `cec-ctl --playback` then `cec-ctl -t0 --image-view-on`. [kernel docs](https://docs.kernel.org/6.10/admin-guide/media/cec.html) HA has `hdmi_cec.power_on` / `hdmi_cec.standby`. [HA docs](https://www.home-assistant.io/integrations/hdmi_cec/) Most PC monitors lack CEC; one Pi 5 user could not turn off a monitor for that reason. [MagicMirror forum](https://forum.magicmirror.builders/post/113932)
- **Presence trigger:** WiZ lights can detect motion over Wi-Fi (SpaceSense, needs 2 WiZ lights 2 m+ apart, processed locally). [WiZ](https://www.wizconnected.com/en-au/explore-wiz/spacesense), [Signify](https://www.signify.com/en-gb/our-company/news/press-releases/2022/20220916-surprisingly-thoughtful-lighting-for-everyone-signify-brings-to-light-motion-detection-technology-spacesense) The HA WiZ integration (local push) exposes occupancy sensors linked to a device, added after the first motion event. Whether SpaceSense shows up there is unverified. [HA docs](https://www.home-assistant.io/integrations/wiz)

## 4. Which Raspberry Pi

### Identify the one you own

- `cat /proc/device-tree/model` prints e.g. "Raspberry Pi 4 Model B Rev 1.4"; older OS images may need `grep Revision /proc/cpuinfo` and the official revision code table. [gist](https://gist.github.com/jperkin/c37a574379ef71e339361954be96be12), [revision codes](https://www.raspberrypi.com/documentation/computers/raspberry-pi.html#new-style-revision-codes)
- No OS? The board is printed with the model name; Pi 5 has a power button and PCIe connector; Zero 2 W is stick-sized with mini HDMI. (Unverified, from general knowledge.)

### Fit for the workload

| | Pi Zero 2 W | Pi 4 | Pi 5 |
|---|---|---|---|
| HA OS supported | No (not listed) | Yes, 2 GB+ | Yes, 2 GB+ |
| Chromium kiosk | No (512 MB, below 1 GB min) | Yes | Yes |
| Idle power | ~0.4 to 0.6 W | 2.6 W | 3.0 W |
| Role | Voice satellite only | Hub if already owned | Hub if buying |

Sources: HA suggests Pi 5 and Pi 4 with at least 2 GB, 32 GB A2 microSD, and an official-grade PSU [HA docs](https://www.home-assistant.io/installation/raspberrypi); kiosk needs 1 GB+ [raspberrypi.com](https://www.raspberrypi.com/tutorials/how-to-use-a-raspberry-pi-in-kiosk-mode/); idle figures [raspberrypi.com](https://www.raspberrypi.com/news/reducing-raspberry-pis-carbon-footprint-with-the-right-low-power-modes/), Zero 2 W [raspberry.tips](https://raspberry.tips/en/raspberrypi-tutorials/raspberry-pi-power-consumption-update-2026-all-models-compared).

- Conflict: HA OS on a dedicated device and a desktop Chromium kiosk do not mix on one Pi (HA OS has no desktop). Options: (a) Raspberry Pi OS with desktop + HA Container in podman + kiosk, losing add-ons; (b) HA OS on the Pi and the dashboard on another device (e.g. the old laptop or the Google TV browser). Inferred from [HA install docs](https://www.home-assistant.io/installation/alternative/).
- Pi 5 halted with `POWER_OFF_ON_HALT=1` draws 0.12 W; suspend 0.35 W. [raspberrypi.com](https://www.raspberrypi.com/news/reducing-raspberry-pis-carbon-footprint-with-the-right-low-power-modes/)
- Camera motion detection: not researched in depth. Pi 5 is the safer pick for it (more CPU headroom).

### Prices (UK, snapshots)

- Official USD RRPs rose in Dec 2025, Feb 2026 and Apr 2026 (4 GB +$25, 8 GB +$50 in April). New Pi 4 3 GB at $83.75. [Feb 2026](https://www.raspberrypi.com/news/more-memory-driven-price-rises/), [Apr 2026](https://www.raspberrypi.com/news/a-new-3gb-raspberry-pi-4-for-83-75-and-more-memory-driven-price-increases/)
- Pi 5 4 GB: £121.34 inc VAT at RS [RS](https://uk.rs-online.com/web/p/raspberry-pi/0219253); 8 GB about £160 to £190 [RS](https://uk.rs-online.com/web/p/raspberry-pi/0219255), [PriceRunner](https://www.pricerunner.com/sp/raspberry-pi.html).
- Pi 4 4 GB: from about £92 ex VAT to £95. [PriceSpy](https://pricespy.co.uk/s/raspberry-pi5)
- Zero 2 W: £14.40 inc VAT (sold out at snapshot). [The Pi Hut](https://thepihut.com/products/raspberry-pi-zero-2-w)
- Given these prices, a used Pi 4 or a mini PC may be better value. Not researched.

### Running cost

Ofgem cap Jan to Mar 2027: 32.69p/kWh. [Ofgem](https://www.ofgem.gov.uk/news/changes-energy-price-cap-between-1-january-and-31-march-2027)

| Device, 24/7 | kWh/month | £/month |
|---|---|---|
| Pi 5 at 3 W | 2.2 | 0.71 |
| Laptop at 4 W | 2.9 | 0.94 |
| Laptop at 10 W | 7.2 | 2.35 |
| Monitor at 15 W (unverified typical) | 10.8 | 3.53 |

## 5. Microphone and speaker

### Recommended options

1. **Home Assistant Voice Preview Edition** (about £46.50 to £59.99; [Pimoroni](https://shop.pimoroni.com/products/home-assistant-voice), [Everything Smart](https://shop.everythingsmart.io/products/home-assistant-voice-preview-edition), [Smart Home Shop UK](https://smarthomeshopuk.com/products/home-assistant-voice-preview-edition)). On-device wake word (microWakeWord: "Okay Nabu", "Hey Jarvis", "Hey Mycroft"); dual mics + XMOS XU316 echo cancellation; speaker "not optimized for listening to music"; 3.5 mm stereo out; ESPHome firmware; needs 5 V 2 A USB-C PSU, not included. [HA](https://www.home-assistant.io/voice-pe/) Best default: no Pi audio config, wake word off the Pi.
2. **Anker PowerConf S330 USB speakerphone** (£69.99 list, seen at £51.99; [Anker UK](https://uk.anker.com/products/a3301), [YPC](https://www.ypc.co.uk/product/anker-powerconf-s330-usb-conference-speaker-for-home-office-smart-voice-enhancement-plug-and-play-360-voice-coverage-via-4-microphones-and-powerful-sound/)). Community-confirmed as satellite mic+speaker on Pi 3/4. [HA forum](https://community.home-assistant.io/t/raspberry-pi-as-a-chapter-5-voice-assistant/656379) Doubles as a desk speakerphone for calls. Jabra Speak2 40 is similar at about £80 to £88. [PriceSpy](https://pricespy.co.uk/audio-video/speakers/portable-speakers/jabra-speak2-40-uc--p9865830)
3. **ReSpeaker 2-Mics Pi HAT v2.0** (cheapest, needs a speaker). v2.0 switched codec to TLV320AIC3104 "enabling support for Raspberry Pi 5"; v1 driver install no longer works on current Pi OS. [Seeed wiki](https://wiki.seeedstudio.com/respeaker_2_mics_pi_hat_raspberry_v2/), [Seeed](https://www.seeedstudio.com/ReSpeaker-2-Mics-Pi-HAT-p-2874.html)

Not recommended: ESP32-S3-BOX-3 (about £60, often sold out; LCD adds cost if you only need voice). [The Pi Hut](https://thepihut.com/collections/adafruit/products/espressif-esp32-s3-box-3), [smarthomeexplorer](https://www.smarthomeexplorer.com/reviews/smart-speakers/esp32-s3-box-3)

### Satellite software for a Pi-based mic

- wyoming-satellite is deprecated. [GitHub](https://github.com/rhasspy/wyoming-satellite)
- Successor: Linux Voice Assistant (experimental), ESPHome protocol, mDNS discovery, local wake word (openWakeWord or microWakeWord), mic must do 16 kHz mono, runs on 512 MB. [GitHub](https://github.com/OHF-Voice/linux-voice-assistant)

### Speech pipeline and budget

- HA Cloud (now "Home Assistant Link"): $6.50/month or $65/year. Over budget. [Nabu Casa](https://www.nabucasa.com/pricing/), [HA](https://www.home-assistant.io/link/)
- Local options: Speech-to-Phrase runs on low-power hardware but only for predefined home-control phrases; Whisper needs at least an N100-class CPU. [HA](https://www.home-assistant.io/voice-pe/)
- AI conversation agents (OpenAI etc.) plug into Assist. [HA](https://www.home-assistant.io/voice_control/) Pay-per-use cloud STT/LLM cost not researched here.

### Bluetooth speaker caveat

- Not checked against primary sources. Common issues: reconnect after reboot, added latency, speaker auto-sleep. A wired or USB speaker avoids all three.

## 6. PS5 and WiZ

- No native WiZ or PS5 light integration found. One guide states PS5 has no native smart light settings. [acciyo (low trust)](https://www.acciyo.com/is-philips-hue-compatible-with-ps5/)
- Likely link: **WiZ HDMI Sync Box** (launched Apr 2025): sits between source and TV, reads the video signal, auto-starts sync when the HDMI source has a signal; built-in mic for audio sync. [Signify UK](https://www.signify.com/en-gb/our-company/news/press-releases/2025/20250429-unleash-colors-from-your-tv-screen-with-new-wiz-sync-box) HDMI 2.0, so 4K60 max and one input. [hifi.de](https://hifi.de/news/wiz-hdmi-sync-box-startet-signify-macht-sich-selbst-konkurrenz-230353), [PC-Welt](https://www.pcwelt.de/article/2768229/philips-hue-guenstige-alternative-hdmi-synchronisationsbox-wiz-hdmi-snyc-box.html)
- Other possibilities: WiZ Music Sync via phone mic [T3](https://www.t3.com/news/wiz-smart-lights-can-now-sync-up-to-your-music-through-your-wi-fi-connection), or a Google Home/Alexa routine. Ask the user.
- **HA PlayStation Network integration** (since 2025.7): media player per console with game title and art; Online status sensor (Online, Offline, Away, Online on PS App); Last online; Now playing; trophies. Cloud polling every 30 s; needs an NPSSO token valid 2 months (logging out of playstation.com kills it). Supports PS5, PS4, PS3, Vita, PC. [HA docs](https://www.home-assistant.io/integrations/playstation_network/)
- Logging: trigger on Now playing changes to record game sessions. Token renewal every 2 months is a chore to plan for.
- Cross-check: the HA WiZ integration is local push and can control the same lights, so HA could set a "gaming" scene when PSN shows a game. [HA docs](https://www.home-assistant.io/integrations/wiz)

## Open questions / unverified

- Exact Google TV model (Streamer, old Chromecast, or TV with Google TV built in). Changes ADB steps and debloat targets.
- Which Pi model is owned. Run `cat /proc/device-tree/model`.
- Monitor model: does it support HDMI-CEC, and what is its standby draw?
- Does "remapping" mean keys or repurposing? Laptop model and measured idle watts.
- What actually links PS5 and WiZ today (Sync Box? routine?).
- Whether OTA updates re-enable packages disabled with `pm disable-user`.
- Cast receiver package name (`com.google.android.apps.mediashell`) not verified.
- Whether HA surfaces WiZ SpaceSense as an occupancy entity.
- Podman with HA Container not explicitly documented (OCI-compatible runtimes are allowed).
- Cost of pay-per-use cloud STT/TTS and LLM as an alternative to HA Cloud.
- Whether there is a 2026 successor to Voice Preview Edition (none found).
- Monitor power figure (15 W) in the cost table is an assumption.
