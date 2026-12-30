# Camera FCC ID 2A296-M1, and a voice path without soldering

Researched 2026-12-30. Builds on [alibaba-mini-cam.md](alibaba-mini-cam.md), [echo-dot3-flash.md](echo-dot3-flash.md) and [alexa-repurpose.md](alexa-repurpose.md). Doesn't repeat them.

## Summary

**Camera (2A296-M1)**

- **What it is:** an "M1 Network camera" from Shenzhen Ou Nuo Fa Electronics Technology Co., Ltd., granted 2025-08-05. "model 0 N F" on the label is almost certainly "ONF", short for Ou Nuo Fa. The camera itself has no model name beyond M1.
- **The FCC manual names the app and the SSID.** The app is **CY365**. In AP mode the Wi-Fi name starts with **`EEE`** or **`FFF`**. It has a battery and an ON button.
- **A working local client exists for this exact family.** [26medias/CY365-wifi-camera-reverse-engineering](https://github.com/26medias/CY365-wifi-camera-reverse-engineering) streams a CY365 camera with an `EEE-` device ID over the LAN as MJPEG, with no app, cloud or account. Its reference camera runs firmware `CYCAM_T99_v32_0226` on a Beken BK7252. Ou Nuo Fa also holds FCC ID 2A296-T99-2, so T99 is probably their own product line.
- **Stock aiopppp, cam-reverse and A9_PPPP will not work out of the box.** The camera ignores discovery packets unless they're encrypted with its own 4-byte key `3c c4 68 0a`. aiopppp works if you change that one constant (I checked: it produces the documented bytes `9f a1 ee b9`).
- **Expect a poor picture:** MJPEG at 640x480, low frame rate, and a sleep cycle where it wakes about every 30 s and streams in bursts. Fine for a "clothes on the rack: yes/no" snapshot, bad for video. No RTSP, no custom firmware.
- **Confidence:** high on the app, SSID and vendor (from the FCC manual). Medium-high that the 26medias client works: same app, same prefix and probably the same factory, but a different model number. The SoC (BK7252) is inferred and not confirmed from the M1 internal photos.
- **Verdict:** worth a 30-minute test with no hardware work. If it fails or the picture is too poor, buy the Tapo C100 (about £15) from the earlier note.

**Echo Dot 3 without soldering**

- **No solder-free unlock exists for the Dot 3 (donut).** The only route is a bootrom exploit through test pads on the main board. Every option means opening the case. The pogo-pin and wire jigs avoid soldering but need a 3D printer and are flaky. There is no software-only exploit.
- **The solder-free route to a flashed Echo is a different Echo.** echo-dot-assist lists the Echo Dot 2nd gen (RS03QR), Echo Input, and Echo Show 5/8 (1st and 2nd gen) as "micro-USB, no soldering". A used Dot 2 costs about £15 to £40 on eBay UK. The catch: the project warns newer Echo firmware may not unlock.
- **Soldering iron:** a Pinecil V2 is $25.99 from PINE64 but £45 to £63 from UK resellers. A basic 60 W kit is about £15 to £25 (unverified). It's worth buying only if you'd also build ESP32 sensors; for the Dot 3 alone, no.
- **Recommendation:** start free with the stock Echo, a dev-mode custom skill and HA "Alexa Devices" for spoken replies. If "Alexa, ask house ..." is unacceptable, buy a used Echo Dot 2nd gen (about £15 to £40) and flash it without soldering. Buy the HA Voice Preview Edition (about £52 to £60) only if you want an official, supported device with no Amazon parts. Skip the ESP32-S3-BOX-3: it costs about the same, is often out of stock and has weaker mics.

## Part A: camera 2A296-M1

### A1. FCC filing

| Field | Value | Source |
|---|---|---|
| Grantee | Shenzhen Ou Nuo Fa Electronics Technology Co., Ltd., Longhua District, Shenzhen | [fccid.io/2A296](https://fccid.io/2A296) |
| Other filings | 2A296-X5 (2021-09-27), 2A296-Y3 (2025-04-01), 2A296-T99-2 (2025-07-22), all "Network camera" | [fccid.io/2A296](https://fccid.io/2A296) |
| Product | "Network camera", model M1, trade mark N/A | Test report p.1, [DL Testing report DLE-250612034R](https://fccid.io/2A296-M1/Test-Report/Test-report-8540134) |
| Dates | Tested 12 to 30 Jun 2025. Granted 2025-08-05 | [fccid.io/2A296-M1](https://fccid.io/2A296-M1) |
| Radio | 2412 to 2462 MHz, 2.4 GHz only, 20/40 MHz bandwidth, 3.8 mW conducted | [fccid.io/2A296-M1](https://fccid.io/2A296-M1) |
| App | **CY365** (QR code plus caption) | [User manual, page 1](https://fccid.io/2A296-M1/User-Manual/Users-Manual-8540141) |
| AP SSID | "WIFI starting with EEE or FFF". Reset: pin in the reset hole for 8 s, wait about a minute | User manual |
| Power | Battery. "Press and hold ON, the blue light is turned on". The red light shows charging | User manual |
| Internal photos | Small square case, one green PCB, a LiPo pouch cell of about 30x20 mm. Chip markings aren't legible in the page I could read | [Internal photos](https://fccid.io/2A296-M1/Internal-Photos/Internal-photos-8540132) |
| Schematics, block diagram, operational description | Confidential, so not public | fccid.io listing |

Not found: resolution, SoC part number, firmware version. fccid.io rate-limited the exhibit pages after the first page of each one.

Sister filing 2A296-Y3 uses the Yoosee app ([manuals.plus listing found by search](https://manuals.plus/yoosee/2a296-y3-network-camera-manual), not fetched), so this vendor ships more than one app family. M1 is CY365.

### A2. Mapping to the known families

- [Palant's PPPP overview](https://palant.info/2025/11/05/an-overview-of-the-pppp-protocol-for-iot-cameras/) puts CY365 (`shix.cy.camera`) in the **SHIX JSON** family, alongside 365Cam, HDWifiCamPro and VI365. Its typical prefixes are `DGB`, `DGO*`, `PIZ` and so on. `EEE` and `FFF` aren't in that list. Palant warns that these apps support many prefixes beyond the typical ones.
- **26medias/CY365-wifi-camera-reverse-engineering** (Node, no dependencies, about 270 lines, 3 stars, pushed 2026-09). The reference unit has app CY365, device ID `EEE-...`, firmware `CYCAM_T99_v32_0226`, a BK7252 SoC, and MJPEG at 640x480 over UDP PPPP. Findings ([README](https://github.com/26medias/CY365-wifi-camera-reverse-engineering), [PROTOCOL.md](https://github.com/26medias/CY365-wifi-camera-reverse-engineering/blob/main/PROTOCOL.md)):
  - The cipher is aiopppp's XOR1 table, but with key `[0x3c, 0xc4, 0x68, 0x0a]`. A LanSearch sent in plain text or with aiopppp's key gets "total silence".
  - The cloud config is broken: it sends Hello to `0.0.0.0`. So in practice it is LAN-only, which is good for privacy.
  - Default login is `admin` / `6666`, sent in plain JSON in every command.
  - Output is `/stream` (MJPEG) and `/snapshot` on port 8091.
  - The camera sleeps and wakes about every 30 s. The first frame can take up to a minute.
  - The author's verdict: "the CY365 is a poor camera". It's low fps, stalls on motion, and streams in bursts.
- **RomuaIdo/cy365-local-camera** (Python stdlib, 0 stars, pushed 2026-11). Same firmware string `CYCAM_T99_v32_0226`. It does live MJPEG and IMA ADPCM audio, and can switch the blue LED and IR cut. That unit had no SD slot. Its DID format is "3 letters, 6 digits, 5 letters" ([README](https://github.com/RomuaIdo/cy365-local-camera), [capabilities](https://github.com/RomuaIdo/cy365-local-camera/blob/main/docs/camera-capabilities.md)).
- **inartin/365cam-stream** (Python, built on aiopppp). Tested only on `DGOH`. A CY365 user reported it not working; [issue #1](https://github.com/inartin/365cam-stream/issues/1) is unresolved.

| Client | Likely to work on M1? | Confidence |
|---|---|---|
| 26medias CY365 client (Node) | Yes, if the DID starts `EEE` | Medium-high |
| RomuaIdo cy365-local-camera (Python) | Probably. Same firmware family | Medium |
| aiopppp with `XOR1_ENC_KEY = (0x3c, 0xc4, 0x68, 0x0a)` | Probably. 26medias says the rest of aiopppp's session and JSON handling is "correct" | Medium |
| Stock aiopppp / 365cam-stream | No. Wrong key, so the camera stays silent | High |
| cam-reverse | No. It covers iLnk binary cams | High |
| A9_PPPP | No. Different key | High |
| RTSP / ONVIF | No. BK7252 MCU cams have no RTSP | High |
| FFF-prefix units | Unknown. They may use a different key, which you'd recover with the 26medias section 9 method (packet capture plus brute force) | Low |

### A3. No-hardware test plan (about 30 min)

On the Mac. Run natively, not in Podman: discovery uses UDP broadcast.

1. **Charge and power on.** Plug in micro USB (red light = charging), then hold ON until the blue light shows.
2. **AP SSID check (2 min).** Open Wi-Fi settings on the Mac. Look for `EEE...` or `FFF...`. If nothing shows, put a pin in the reset hole for 8 s and wait a minute. Write down the full SSID. It's probably the device ID; that's unverified.
3. **Pair with the CY365 app (5 min).** Install CY365 (`shix.cy.camera`), join the camera's AP from the phone, add the camera and give it your 2.4 GHz home Wi-Fi. Copy the Device ID from "Camera set up". Change the password from `6666` if the app asks; you'll need it later.
4. **Find it on the LAN (3 min).**
   ```sh
   brew install nmap node
   arp -a                                  # before and after pairing, or check the router's DHCP list
   sudo nmap -sU -p 32108,32100 <cam-ip>   # expect 32108 open|filtered
   sudo nmap -sS -p- --min-rate 2000 <cam-ip>   # expect almost nothing open
   ```
   The camera sleeps, so repeat the scan if it looks dead.
5. **26medias client (5 min).**
   ```sh
   git clone https://github.com/26medias/CY365-wifi-camera-reverse-engineering cy365 && cd cy365
   cp config.example.sh config.sh   # set DID='EEE-xxxxxx-XXXXX', PASSWORD
   ./run-cy365.sh                   # open http://localhost:8091/  (/snapshot for one JPEG)
   ```
   Wait up to 60 s for the first frame.
6. **Python option: patched aiopppp (5 min).** Use this if you want it inside the Python hub.
   ```sh
   python3 -m venv .venv && . .venv/bin/activate && pip install aiopppp
   ```
   Test script outline (`cy365_test.py`):
   ```python
   import aiopppp.encrypt as enc
   enc.XOR1_ENC_KEY = (0x3c, 0xc4, 0x68, 0x0a)   # CY365 key, per 26medias PROTOCOL.md
   from aiopppp.__main__ import main              # then run as python -m aiopppp would
   main()  # args: -u admin -p <password>; open http://localhost:4000
   ```
   Check `aiopppp/__main__.py` for the real entry-point name. Discovery needs repeated broadcasts because the camera sleeps; aiopppp re-broadcasts every 10 s by default. Unverified against a real CY365.
7. **Offline check (5 min).** Block the camera's internet on the router and power cycle it. Repeat step 5. 26medias says the cloud path is already dead on their unit, so this should pass.
8. **Quality check.** Run `curl -o s.jpg http://localhost:8091/snapshot`, then check the size with `sips -g pixelWidth -g pixelHeight s.jpg`. Turn the lights off to test IR. Point it at the rack.
9. **If the SSID starts `FFF` and step 5 gets silence:** the key is probably different. Your options are a capture-and-brute-force (26medias section 9) or the Tapo C100. Take the Tapo unless you want the puzzle.

go2rtc source once it works: `rack: http://<hub-ip>:8091/stream`.

## Part B: Echo Dot 3 (D9N29T) without soldering

### B1. Solder-free unlock options

- **No software-only route.** The donut unlock is kamakiri-donut, a MediaTek bootrom exploit that needs USB D+/D- through test pads TM4/TM5 (plus ground on TM3). The Dot 3 "has no USB socket; its USB data lines end on test pads on the main board. The case has to be opened" ([echo-dot-assist donut README](https://github.com/Gamer92000/echo-dot-assist/blob/main/devices/donut/README.md#usb-access)). firebreak's donut entry lists builds only and has no remote route ([firebreak devices.md](https://github.com/bboe/firebreak/blob/main/docs/devices.md#donut)).
- **Pogo-pin holder** ([Printables 1904685](https://www.printables.com/model/1904685-echo-dot-3-donut-pogo-pin-holder-for-tm3-tm4-tm5-s)) and **wire-only jig** ([MakerWorld 3551062](https://makerworld.com/cs/models/3551062-echo-dot-3-usb-jig)). Both are 3D prints, and you still open the case. The project warns that "pressed-on contacts (the bare wires most of all) can lose contact and break off the unlock midway", though you can reseat and retry. Both pages returned 403, so the parts list isn't verified. Pogo pins normally need a wire soldered or crimped onto them, which may defeat the point. Cost: pogo pins about £5 plus a print, so you need access to a printer or a print service.
- **Clip-on probes:** no source found for SOIC clips or hook probes on these pads. TM3/4/5 are flat test pads, not chip legs, so a hook clip has nothing to grab. Hand-holding probes for the minutes the unlock and fastboot run isn't realistic, and fastboot at USB high speed fails on bad contact (`error -71`, from the earlier note). I rate this as impractical.
- **Verdict:** without soldering, the Dot 3 is only usable stock.

### B2. If you buy an iron

| Item | UK price | Notes |
|---|---|---|
| Pinecil V2 | $25.99 at [PINE64](https://pine64.com/product/pinecil-smart-mini-portable-soldering-iron/) (import, shipping and VAT extra). £45 at [Mechboards](https://mechboards.co.uk/products/pine64-pinecil-v2-smart-mini-portable-soldering-iron) (out of stock when searched), £63 at [RoboSavvy](https://robosavvy.co.uk/pinecil-smart-mini-portable-soldering-iron.html) | Needs a USB-C PD charger, 45 W or more. A laptop charger works |
| Generic 60 W adjustable kit (iron, stand, solder, tips) | about £15 to £25 on Amazon UK (unverified) | Good enough for TM pads with a fine tip |
| Flux pen, 0.6 mm leaded solder, brass tip cleaner | about £8 | Flux makes or breaks fine pads |

The £25 to £30 Pinecil figure in the brief doesn't hold in the UK. Buy direct from PINE64, or get a generic kit.

What an iron enables here, beyond the Dot:

1. **ESP32 sensors with ESPHome:** temperature, humidity, CO2 (SCD40), mmWave presence (LD2410) for rooms, and a door or window reed switch. Most breakout boards ship with loose header pins you have to solder. This is the biggest win.
2. **An ESP32 voice satellite** (INMP441 mic plus MAX98357 amp, about £10 of parts) with ESPHome `voice_assistant`. Cheaper than the Voice PE, but the audio is worse.
3. **Repairs:** USB cables, broken headphone jacks, loose barrel jacks, battery tabs on small gadgets.
4. **Flashing other cheap devices:** some Tuya plugs and bulbs need wires on UART pads to load OpenBeken or ESPHome.
5. **Other Echos:** the Echo 4 and Dot 4/5 in echo-dot-assist also need pads soldered.

Worth it if you'd do at least item 1. For the Dot 3 alone, no: B3 gets there without one.

### B3. Solder-free voice paths

| Option | Cost | What you get | Source |
|---|---|---|---|
| Stock Echo + dev-mode custom skill + HA Alexa Devices | £0 | Amazon STT and wake word. "Alexa, ask house ..." phrasing, about an 8 s reply cap. Alexa Devices Speak/Announce gives late replies. Amazon hears everything | [alexa-repurpose.md](alexa-repurpose.md) section 2-3 |
| **Used Echo Dot 2nd gen (RS03QR), flashed with echo-dot-assist** | about £15 to £40 used, eBay UK search snapshots (unverified) | Same hassmic/HA satellite as the Dot 3 would get, "micro-USB, no soldering". Tested on a real Dot 2 on 2026-09-28 | [echo-dot-assist README](https://github.com/Gamer92000/echo-dot-assist#supported-echos), [biscuit README](https://github.com/Gamer92000/echo-dot-assist/blob/main/devices/biscuit/README.md) |
| Echo Input / Echo Show 5 or 8 (used), same project | varies | Also no soldering. The Input has no speaker | same README |
| HA Voice Preview Edition | about £52 to £60: [Everything Smart](https://shop.everythingsmart.io/products/home-assistant-voice-preview-edition) £52, [Smart Home Shop UK](https://smarthomeshopuk.com/products/home-assistant-voice-preview-edition) £59.99, [Pi Hut](https://thepihut.com/products/home-assistant-voice-preview-edition) sold out (search snapshots) | Official, supported, good mics, no Amazon, no brick risk | [home-assistant.io/voice-pe](https://www.home-assistant.io/voice-pe/) |
| ESP32-S3-BOX-3 | £55.50 [Pimoroni](https://shop.pimoroni.com/products/espressif-esp32-s3-box-3) (wholesale feed shows out of stock), £60 [Pi Hut](https://thepihut.com/products/espressif-esp32-s3-box-3) (sold out) | Screen, but weaker voice hardware than the Voice PE at the same price | search snapshots |
| USB speakerphone on the laptop + push-to-talk | about £20 to £40 for a class-compliant (UAC) unit (unverified), or £0 with the laptop's built-in mic | Only works if the laptop lives in that room. No wake word unless you run openWakeWord on the laptop | none verified |

Dot 2 caveat: the biscuit README says "The older the Echo's firmware, the likelier the unlock works ... Never let the Echo update". A used unit that was online recently may be on firmware that won't unlock. Which versions still work "is not tracked here (the XDA thread may know)". Ask the seller for an unused or long-unplugged unit, and don't set it up before flashing.

**Recommendation, in order:**
1. Now, for free: stock Dot 3 + custom skill + Alexa Devices announcements.
2. If the phrasing or Amazon dependency bothers you: a used Echo Dot 2nd gen for about £15 to £40, flashed with echo-dot-assist. It's the cheapest real HA satellite with no soldering. Accept some risk that the unlock fails.
3. If you want zero risk and support: the HA Voice Preview Edition at about £52 to £60.
4. Skip the S3-BOX-3, and skip the speakerphone unless the laptop is already in the room.

## Open questions / unverified

- M1 SoC: BK7252 is inferred from two CY365 `CYCAM_T99` units, not read from M1 internal photos. fccid.io blocked the photo pages after page 1.
- Whether M1 firmware uses the same key (`3c c4 68 0a`) as T99. The `FFF` prefix may mean a second key.
- Whether the AP SSID equals the device ID on this model.
- M1 resolution (640x480 is the T99 figure), SD slot, and whether the sleep cycle stops on USB power.
- The aiopppp patch is checked only offline (the discovery bytes match). There's no end-to-end test against a CY365.
- Pogo jig parts lists (Printables and MakerWorld returned 403), and whether wires must be soldered to the pins.
- UK prices: generic iron kit, USB speakerphone and used Echo Dot 2 are unverified snapshots. Voice PE and S3-BOX-3 stock changes often.
- Which Echo Dot 2 firmware versions still unlock (XDA thread not fetched).
