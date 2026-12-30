# Alibaba "4K" mini Wi-Fi camera: identification, local streaming, fallback

Researched 2026-12-30. Primary sources where possible. Forum claims are marked as such.

## Summary

- **What it probably is:** a cheap "A9"/"X5"-style mini cam. These use a Wi-Fi MCU (Beken BK7252, Taixin TXW81x, XR872), not a Linux SoC. Video is MJPEG at low resolution, so "4K" is marketing. Pair it with its app, then use the access point SSID or device ID prefix (e.g. `FTYC`, `DGOK`, `BHCC`) to work out the family.
- **Local streaming:** usually possible without the app, through reverse-engineered PPPP clients, but which client works depends on the prefix:
  - `cam-reverse` covers iLnk binary cams (YsxLite/FtyCamPro, prefixes `FTYC`, `BATC`, `PTZ...`)
  - `aiopppp` covers SHIX JSON cams (`DGOK`, `DGB`) and some binary ones
  - `A9_PPPP` covers HDWiFiCam Pro (`DGOA`, `DGOC`)
  - Little Stars (`ACCQ`) and LookCam (`BHCC`/`FHBB`/`GHBB`) have no confirmed working client
  - RTSP/ONVIF are rare on this class. V380-family cams sometimes have it.
- **Custom firmware:** none usable for these MCU cams yet. OpenBK7252, OpenXR872 and OpenTXW81X boot but have no camera support. OpenIPC only covers Linux SoCs (Anyka AK3918, Ingenic T31, SigmaStar). Those turn up in the bigger V380/LookCam-style cams, not in A9 minis.
- **Privacy:** block the camera's internet access. cam-reverse says local streaming keeps working with outbound traffic blocked, and recommends it. PPPP security is very weak.
- **Micro USB:** expect power and charging only. Some "camcorder" models may show up as USB mass storage for the SD card. No source confirms UVC webcam mode on A9-class cams. Check it in 1 minute with `lsusb`.
- **If it fails:** buy a Tapo C200 (about £18 on Amazon UK) or C100 (about £15). Both have official RTSP and stream locally with internet blocked (forum reports). A generic 1080p UVC webcam is about £13 to £16 if the laptop sits near the rack.
- **Washing rack:** a periodic snapshot plus a Jev "is washing on the rack" check is realistic in daylight or room light. With IR night vision the image goes greyscale and clothes still show, but take daytime snapshots for the main signal.
- **Video:** worth it for short event clips (10 s around a motion trigger) and a daily timelapse. At 480p H.264 that's about 0.5 to 1 MB per clip and a few MB per timelapse day, so storage is negligible.

## 1. Identifying the camera family

What to check, in order:

1. **Box, manual, app QR code.** The QR code in the manual usually opens a specific app (YsxLite, HDWiFiCam Pro, Little Stars, LookCam, V380, CamHi, iWFCam). The app name decides almost everything below.
2. **Access point SSID.** Hold reset until the LED blinks slowly (AP mode). The SSID is usually the device ID, e.g. `FTYC811847AGFDZ` ([cam-reverse](https://github.com/DavidVentura/cam-reverse)). The letter prefix maps to an app and protocol:

| Prefix | App | Protocol family | Local client |
|---|---|---|---|
| `FTYC`, `FTY`, `BATC`, `BATE`, `PTZ`, `PTZA`, `TBAT` | YsxLite, FtyCamPro | iLnk binary | cam-reverse, aiopppp (binary, initial) |
| `DGOK`, `DGB`, `DGO*`, `PIZ` | HDWiFiCam Pro, 365Cam, CY365, VI365 | SHIX JSON | aiopppp, A9_PPPP (`DGOA`/`DGOC`) |
| `ACCQ`, `BCCA`, `CAMA` | Little Stars / JXLCAM | CGI | none confirmed |
| `BHCC`, `FHBB`, `GHBB` | LookCam | JSON | none confirmed |
| `AAFF`, `SSAA`, `PPPP`, ... | CamHi | binary (HiChip, usually Linux SoC, often has RTSP) | try RTSP first |

   Prefix to app mapping: [Palant, PPPP protocol overview, 2025-11](https://palant.info/2025/11/05/an-overview-of-the-pppp-protocol-for-iot-cameras/). Client support: [aiopppp](https://github.com/devbis/aiopppp), [A9_PPPP](https://github.com/datenstau/A9_PPPP).
3. **Network scan** once it's on your Wi-Fi: open TCP ports (554 for RTSP, 80/8080 for web UI, 23 for telnet) and UDP 32108 (PPPP LAN discovery, per Palant). Commands are in the checklist.
4. **Opening it** (optional): the chip marking tells you the platform. BK7252, TXW817 or XR872 means MCU, MJPEG-only, no OpenIPC. AK3918, T31 or SSC3xx means a Linux SoC, where OpenIPC may apply.

## 2. Can it stream locally to Linux

### RTSP / ONVIF

- Uncommon on A9/X5 minis. The HA A9 thread has no confirmed RTSP. One user tried `ceshi.ini` with `rtsp = 1` on the SD card and still found no open port ([HA thread p.19](https://community.home-assistant.io/t/popular-a9-mini-wi-fi-camera-the-ha-challenge/230108?page=19)).
- V380-family: RTSP and ONVIF are reportedly off by default and unlocked with an SD card file ([gist](https://gist.github.com/SolveSoul/9be5d9599c8b4b59f7cfa4cd0ce79c9c)). Reported URLs are `rtsp://IP:554/live/ch00_0` and `/live/ch00_1` ([iSpy](https://www.ispyconnect.com/camera/v380), forum). Unverified per model.
- One Thulinma post says A9 cams have no H.264 encoder, only low-res MJPEG ([HA thread](https://community.home-assistant.io/t/popular-a9-mini-wi-fi-camera-the-ha-challenge/230108/46)).

### Reverse-engineered PPPP clients

- **cam-reverse** (Node). Supports "X5"/"A9" iLnk cams used with YsxLite, chip TXW817. It runs an MJPEG HTTP server on port 5000 (about 350 ms latency), grabs single frames, plays audio, and can pair blank cams to Wi-Fi. The README says outbound blocking "won't affect the HTTP server". The cams beacon every 8 to 10 s to hardcoded IPs (139.155.68.77, 119.45.114.92, 162.62.63.154, 3.132.215.40). [github.com/DavidVentura/cam-reverse](https://github.com/DavidVentura/cam-reverse)
- **aiopppp** (Python, `pip install aiopppp`). Covers JSON prefixes `DGOK` and `DGB`, plus binary `PTZA`, `FTYC` and `BATE`. It doesn't support Little Stars or port-20190 cams. Test server: `python -m aiopppp -u admin -p 6666`, then open `http://localhost:4000`. Discovery is UDP 32108, same subnet. There is also an HA component, [pppp_camera](https://github.com/devbis/pppp_camera). [github.com/devbis/aiopppp](https://github.com/devbis/aiopppp)
- **A9_PPPP** (Node). Covers HDWiFiCam Pro `DGOA`/`DGOC` and serves MJPEG on port 3000. It's small and unmaintained. [github.com/datenstau/A9_PPPP](https://github.com/datenstau/A9_PPPP)
- Python fits the hub best: aiopppp could be imported directly into the service.

### go2rtc

- go2rtc has no source for A9/YsxLite/LookCam/V380 PPPP. Its CS2/TUTK code is only used inside the `xiaomi` and `wyze` sources ([go2rtc README](https://github.com/AlexxIT/go2rtc)).
- It can still be the front end. Point it at the MJPEG URL from cam-reverse or aiopppp, or at RTSP if the cam has it. go2rtc then re-serves RTSP/WebRTC/snapshots to everything else.

### Custom firmware

- OpenIPC supports Anyka AK3918EV300, many Ingenic T31 variants and SigmaStar ([openipc.org Anyka](https://openipc.org/cameras/vendors/anyka), [Ingenic](https://openipc.org/cameras/vendors/ingenic?locale=en)). It does nothing for BK7252/TXW81x/XR872.
- OpenBK7252 and OpenXR872 boot on A9 cams but have "no camera support at this stage". OpenTXW81X is in development (HA thread p.20, Apr to Aug 2025, links to [elektroda](https://www.elektroda.com/rtvforum/topic4033757.html)).
- Anyka LookCam-style cams: root via SPI flash dump, then `ak_rtsp_demo` (unauthenticated RTSP). Heavy effort. [github.com/Nemobi/Anyka](https://github.com/Nemobi/Anyka)
- Ingenic T31 Tuya-like cams: [ingenic-stream-hack](https://github.com/Drafteed/ingenic-stream-hack) LD_PRELOAD hook that feeds go2rtc. Needs root.
- Verdict: not worth flashing. If no PPPP client works, buy a Tapo.

### Micro USB as webcam

- No source confirms UVC on A9-class cams. In the HA thread people used the micro USB data pins as a serial console (Rx on D+, Tx on D-), which suggests no USB device stack. Unverified for your exact model. The "camcorder" wording hints it may expose the SD card as mass storage.

## 3. Security and privacy

- PPPP security is poor: obfuscation rather than encryption, short hardcoded keys, no password checks on LookCam, enumerable device IDs, and "supernodes" relaying other people's traffic ([Palant](https://palant.info/2025/11/05/an-overview-of-the-pppp-protocol-for-iot-cameras/)).
- Block the camera's internet access. PPPP clients reach the camera over the LAN. Use IP-level blocking, not DNS: the beacon IPs are hardcoded (cam-reverse), and PPPP falls back to TCP 443 to get through firewalls (Palant).
- Ways to block it, easiest first:
  1. Router per-device "block internet" or parental controls on the camera MAC. Not a guest network: those isolate the camera from the laptop too.
  2. Make the laptop the camera's access point (NetworkManager hotspot or hostapd) with forwarding dropped for the camera's IP. The camera then only ever sees the laptop. Unverified in practice, but simple.
  3. OpenWrt router or VLAN with a firewall rule that drops WAN traffic from the camera.
- Does it still work offline? Yes for cam-reverse (README). Not documented for aiopppp or A9_PPPP, so test it (checklist step 8). Pair first while it has internet if the app needs it, then block.

## 4. 15-minute test checklist

On the Mac: `brew install nmap ffmpeg node`. Run the PPPP clients natively, not in Podman: UDP broadcast discovery does not cross the Podman VM on macOS.

1. **Identify (2 min).** Note the app named in the manual or QR code. Power the cam over micro USB, press reset, and record the AP SSID from the Wi-Fi menu. Look up the prefix in the table in section 1.
2. **Pair to home Wi-Fi (3 min).** Use the vendor app. For iLnk cams you can skip the app: join the cam's AP, then
   `node dist/bin.cjs pair --ssid "<home-ssid>" --password "<pw>"`.
   Find the cam's IP in the router's DHCP list, or run `arp -a` before and after.
3. **Port scan (3 min).**
   ```sh
   sudo nmap -sS -p- --min-rate 2000 <cam-ip>
   sudo nmap -sU -p 32108,32100,20190,8600 <cam-ip>
   nmap -p 80,8080,8899,2020,554,8554 --script http-title,rtsp-methods <cam-ip>
   ```
4. **RTSP probe (2 min, only if 554 or 8554 is open).**
   ```sh
   for p in live/ch00_0 live/ch00_1 ch0_0.264 stream1 onvif1 11 h264; do
     ffprobe -v error -rtsp_transport tcp -i "rtsp://admin:@<cam-ip>:554/$p" && echo "OK $p"
   done
   ```
   Also try password `123456`.
5. **PPPP client (3 min), picked by prefix.**
   - iLnk binary: download a release of cam-reverse, then
     `node dist/bin.cjs frame --discovery_ip <cam-ip> --out out.jpg`, then
     `node dist/bin.cjs http_server` and open `http://localhost:5000/`.
   - SHIX JSON: `pip install aiopppp && python -m aiopppp -u admin -p 6666` and open `http://localhost:4000`.
   - HDWiFiCam Pro `DGOA`/`DGOC`: clone A9_PPPP, `npm i`, `node run.js -b <your-subnet>.255`, open `http://localhost:3000`.
6. **USB check (1 min, on any Linux box).** Plug in micro USB with a data cable:
   `lsusb; dmesg | tail -20; v4l2-ctl --list-devices`.
   A `/dev/videoN` means UVC works. A new block device means mass storage only.
7. **Frame quality (1 min).** Check the real resolution: `ffprobe out.jpg`. Turn off the room light to see IR mode. Check that the rack is in frame.
8. **Offline check.** Block the cam's internet on the router, power cycle it, and repeat step 5. If it still streams, it's usable.

Pass means steps 5 and 8 both work. Then put it behind go2rtc:

```yaml
streams:
  rack: http://<hub-ip>:5000/<camera-id>   # cam-reverse MJPEG; check exact path in its web UI
  # rack: rtsp://admin:@<cam-ip>:554/live/ch00_1   # if RTSP worked
  # rack: v4l2:device?video=/dev/video0&input_format=mjpeg&video_size=1280x720&framerate=5   # UVC fallback
```

v4l2 syntax from [go2rtc v4l2 README](https://github.com/AlexxIT/go2rtc/blob/master/internal/v4l2/README.md). Snapshot for the hub: `http://<hub-ip>:1984/api/frame.jpeg?src=rack`. The frame API path is from memory and unverified.

## 5. Fallback if unusable

- **Tapo C200** (pan/tilt, 1080p, IR): about £18 on Amazon UK, low of £17.99 in May 2026 ([camelcamelcamel](https://uk.camelcamelcamel.com/product/B07XR2NWZC), [PriceSpy](https://pricespy.co.uk/home-interior/home-security-cameras/tp-link-tapo-c200--p5206354)).
- **Tapo C100** (fixed, 1080p): about £15 to £16 ([PriceSpy](https://pricespy.co.uk/product.php?p=5314853)).
- Official RTSP: `rtsp://user:pass@IP:554/stream1` (HD) or `/stream2` (SD), with ONVIF on port 2020. Create a "Camera Account" in the Tapo app first ([TP-Link FAQ 2680](https://www.tp-link.com/uk/support/faq/2680/)). go2rtc also has a native `tapo:` source.
- Offline: forum users report RTSP keeps working with internet blocked, but the app shows the camera as offline ([TP-Link community](https://community.tp-link.com/en/home/forum/topic/828494)). Set it up with internet, create the camera account, then block.
- **UVC webcam:** use one only if the laptop can sit with a view of the rack (USB 2 is good to about 5 m). Generic 1080p, 110 degree models cost about £13 to £16 ([latestdeals](https://www.latestdeals.co.uk/deals/yimona-fhd-1080p-usb-webcam-microphone-110-view-pcmac-amazon)). No night vision, and Linux support claims come from sellers. Almost all cheap webcams are UVC, but check with `v4l2-ctl --list-formats-ext`.
- Recommendation: Tapo C100. It has night vision and Wi-Fi placement, and it's a known-good RTSP path for about £15.

## 6. Video use cases worth the effort

Rough storage numbers, my own estimates: 480p H.264 at about 500 kbps is about 3.75 MB/min, or about 225 MB/hour. 480p MJPEG at 5 fps is about 30 to 50 KB per frame.

| Use case | How | Storage |
|---|---|---|
| Event clips | Keep a rolling 5 to 10 s ring buffer. On motion or a Jev hit, save 5 s before and 5 s after. Lets you check what Jev saw. | About 0.6 MB per 10 s clip. 50 a day is about 30 MB a day. |
| Daily timelapse | 1 frame a minute, encoded to MP4 at night with `ffmpeg -framerate 30 -pattern_type glob -i '*.jpg' -c:v libx264 -crf 28 day.mp4`. A cheap "what happened today" review. | About 50 MB a day of JPEGs before encoding, about 3 to 5 MB of MP4 after |
| Physio form review | Record a 30 to 60 s clip on voice command, then compare it with the previous session side by side. Could send 3 to 5 frames (not video) to Jev. | About 4 MB per clip |
| Sleep (if the cam faces the bed) | IR timelapse at 1 frame every 30 s, motion counts only. | Negligible |

A 7-day retention of everything above comes to under 1 GB. Don't send video to Jev. Send selected frames only, which keeps API cost per image.

## 7. Washing rack check

- Feasible: snapshot every 30 to 60 min, or after motion settles, then ask Jev "Are there clothes on the drying rack? yes/no". Gate locally first. If OpenCV frame-diff against the last classified snapshot shows no change in the rack region, reuse the last answer, so only changed frames go to Jev.
- Needs: the rack fills a reasonable part of the frame, with a fixed mount and a fixed ROI crop. Cropping to the ROI before upload cuts tokens and noise.
- IR night vision: the image goes monochrome, clothes are still visible as shapes, and colour is lost. IR LEDs can wash out nearby objects and reflect off windows. Easiest fix: only run the check when the room is lit, or from 08:00 to 22:00. "Left too long" is a duration, so the hub tracks the first-seen time. It doesn't need night frames.
- A9-class cams are MJPEG at about 640x480 to 720p in practice. That's enough for "clothes present: yes/no".

## Open questions / unverified

- The exact family of this unit. It depends on the app or SSID prefix, which the user needs to check.
- Whether aiopppp and A9_PPPP keep working with internet blocked (only cam-reverse documents this).
- Whether any client supports Little Stars (`ACCQ`) or LookCam (`BHCC`) cams locally. As of the 2025 HA thread posts, no.
- UVC or mass storage over micro USB on this model.
- go2rtc snapshot API path, and the cam-reverse per-camera MJPEG URL path.
- Real sensor resolution; "4K" is almost certainly false.
- Tapo C100/C200 prices are 2026 tracker figures. Check on the day you buy.
- Storage figures are estimates, not measured.
