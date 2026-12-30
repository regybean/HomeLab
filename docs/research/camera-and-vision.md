# Camera and vision research

Researched 2026-12-30. Prices are USD as listed. GBP conversions use $1 = £0.75, which I have not verified.

## Summary with direct answers

1. "TypeSafe AI's Jev model" is a real hosted model, not a mistranscription of Meta V-JEPA. Jev (TypeSafe AI, first released Sept 2026) is a "System One" model. You send it state and typed questions, and it returns typed answers with probabilities. Question types are yes/no (Noul), Choice, Score and Box. It accepts JPEG/PNG images behind an opt-in "Danger Zone" header. It costs $0.042 per million input tokens, and output is free. It is API-only, so a Pi just sends HTTP requests. TypeSafe publishes a cookbook that turns feeder-camera frames into a visit log, which is close to this use case. Image support is labelled experimental, and TypeSafe has not yet published how many tokens an image costs.
2. Meta V-JEPA 2 is a self-hosted video encoder (80M to 2B params, MIT licence) that needs a GPU and a trained probe for each task. It is a local model, so it is out of scope and not practical on a Pi.
3. To check a camera, find out whether it exposes RTSP or ONVIF. Then run `ffprobe rtsp://user:pass@IP:554/path` or open the URL in VLC, and use go2rtc's ONVIF autodiscovery. Tapo (wired models) and Reolink work. Wyze needs a bridge or old firmware. Ring needs a community bridge. Nest RTSP ends 25 Jan 2027. A USB webcam or Pi Camera Module avoids all of this.
4. Don't store footage. Keep derived logs (timestamped labels), plus short-lived snapshots for debugging only. A 1-frame-per-minute JPEG archive is about 40 MB/day. Continuous sub-stream video is about 3.7 GB/day. Frigate is overkill on a Pi without an accelerator.
5. Cloud cost fits the budget at a 5-minute interval on almost any cheap model, and at 1 minute only on the cheapest models (Jev, Qwen 3.7 Flash, Mistral 5 Nano, at about $0.60/month). Gemini Flash-Lite at 1 minute is $5.76 to $13.68/month, which is over budget.
6. A local motion gate (OpenCV background subtraction, a few ms per frame on a Pi) cuts cloud calls a lot and is not an ML model. MediaPipe Pose (about 5-6 fps lite) and YOLO nano (about 15 fps on a Pi 5) are small local neural nets. They are "local models" in a loose sense, so this is the user's call.
7. Physio rep counting needs continuous pose keypoints at a few fps. That is too frequent for cloud calls, so it needs either local MediaPipe or a short burst of cloud frames per session.

## 1. TypeSafe Jev and V-JEPA

### Jev (best match)

- Jev is TypeSafe's flagship and first "System One" model. It "returns typed judgments and probabilities rather than generated text" and "also understands images". https://docs.typesafe.ai/concepts/system-one.md
- Question types are Choice, Score, Noul (yes/no probability) and Box (bounding box in an image). https://docs.typesafe.ai/introduction/quickstart.md
- Models are `jev-1.16.0` (LTS, launched 16 Dec 2026, supported to at least 16 Dec 2028), `jev-1.14.0` and `jev-1.13.0`. `jev-latest` points to 1.14. Price is $0.042 per Mtok input and output is free. 1.16 is half price until 31 Dec 2026. Context is 64k per request. Input is text and images, with no native audio or video. https://docs.typesafe.ai/models.md
- Images need the `TypeSafe-Danger-Zone-Images: true` header and are "Dreamer-ready", meaning not production-grade. Each side must be 280 to 1568 px. Images are billed as input tokens, and token-estimation guidance is "coming soon". https://docs.typesafe.ai/images.md
- The feeder-cam cookbook sends 1 frame/sec at 1024x576 with five questions per frame (presence, count, box, species). It reports 101/101 frames correct on bird presence and 132/133 correct species on one 101-second clip. https://docs.typesafe.ai/cookbooks/feeder_watch.md
- Endpoint is `POST https://api.typesafe.ai/v1/systemone`. Python and TS SDKs exist (`typesafe-sdk`, `@typesafe-ai/sdk`), and there is a Claude Code skill (`claude plugin install typesafe@typesafe-ai`). https://docs.typesafe.ai/introduction/quickstart.md
- OpenRouter exposes System One endpoints and maps `jev-*` IDs to `typesafe/`. https://openrouter.ai/docs/client-sdks/python/sdks/systemone/README.md . The OpenRouter model list shows `typesafe/jev-router` with price `-1` (variable). https://openrouter.ai/api/v1/models
- Jev is not trained on customer data. Zero data retention is enterprise only. https://docs.typesafe.ai/legal
- Fit: good for the room log. Per frame, ask Choice "activity" (desk work, gaming, phone, bed, exercising, empty), Noul "person lying down" and Noul "person present". It returns probabilities and confidence, so code can threshold them. This is a closer match than a chat LLM.

### Meta V-JEPA 2 (less likely meaning)

- It is a self-supervised video encoder. Checkpoints are ViT-L 300M, ViT-H 600M and ViT-g 1B. V-JEPA 2.1 adds ViT-B 80M and ViT-G 2B. The licence is MIT. https://github.com/facebookresearch/vjepa2
- Action recognition needs an attentive probe on top (SSv2 and others are provided). https://github.com/facebookresearch/vjepa2
- Hugging Face usage examples move the model to CUDA. https://huggingface.co/docs/transformers/model_doc/vjepa2 . Qualcomm has an NPU build for Snapdragon, not for Pi. https://huggingface.co/qualcomm/V-JEPA-2
- I found no hosted pay-per-call API for it. Verdict: it is a local GPU model, so it is out of scope.

## 2. Checking a camera connects

How to test:
- Run `ffprobe -rtsp_transport tcp rtsp://user:pass@IP:554/path`. It prints the codec and resolution if the stream works. https://ffmpeg.org/ffprobe.html
- Open the same URL in VLC (Media, Open Network Stream). Reolink documents this method. https://reolink.com/blog/ip-kamera-mit-vlc-player-verbinden-anleitung/
- go2rtc's WebUI "Add" page does ONVIF autodiscovery when it is on the same subnet (use host networking in a container). It also has native Tapo, Ring, Nest, Wyze and V4L2/USB sources. https://github.com/AlexxIT/go2rtc/blob/master/internal/onvif/README.md , https://github.com/AlexxIT/go2rtc

By brand:

| Camera | Local stream | Notes | Source |
| --- | --- | --- | --- |
| Tapo C100/C200 (wired) | RTSP `rtsp://IP:554/stream1` (HQ) and `/stream2` (LQ). ONVIF Profile S on port 2020 | Create a "Camera Account" in the Tapo app. Battery models and C410/C420/C425/D230 lack RTSP. Only two of Tapo Care, SD recording and NVR/ONVIF can run at once | https://www.tp-link.com/support/faq/4465/ |
| Reolink (wired) | RTSP `/Preview_01_sub` or `/h264Preview_01_sub` on port 554 | Enable RTSP in network settings | https://support.reolink.com/hc/en-us/articles/900000630706 |
| Wyze v3/v4 | No official RTSP now | The RTSP beta firmware is old and unpatched. Use go2rtc native Wyze (needs DTLS firmware and a Wyze API key) or docker-wyze-bridge. v4 broke on some firmware | https://github.com/AlexxIT/go2rtc/blob/master/internal/wyze/README.md , https://forums.wyze.com/t/wyze-v4-docker-wyze-bridge-iotc-er-timeout-401-client-error/342218 |
| Ring | No official RTSP | ring-mqtt (community) runs an RTSP gateway | https://github.com/tsightler/ring-mqtt |
| Google Nest | Via Device Access API only | RTSP only for legacy cams still in the Nest app, ending 25 Jan 2027. Otherwise WebRTC. Streams last 5 minutes and must be extended | https://developers.google.com/nest/device-access/api/camera |
| Blink | No local stream found | Not in go2rtc's source list (unverified beyond that) | https://github.com/AlexxIT/go2rtc |
| USB webcam / Pi Camera Module | Direct (V4L2 / libcamera) | No cloud, no account, no RTSP. The Pi reads frames itself | https://github.com/AlexxIT/go2rtc/blob/master/internal/v4l2/README.md , https://www.raspberrypi.com/documentation/computers/camera_software.html |

Frigate's docs say WiFi cameras are "not recommended as their streams are less reliable" and prefer H.264 with sub-streams. https://docs.frigate.video/frigate/hardware

Recommendation: if the camera is unknown or cloud-locked, a USB webcam on the Pi is the simplest and most private choice for a single room.

## 3. Store footage or not

- Privacy: a camera that covers only your own home generally falls under the domestic exemption from UK GDPR. The ICO guidance is under review after the Data (Use and Access) Act 2025. https://ico.org.uk/for-the-public/home-cctv-systems . Sending frames to a cloud model still means a third party sees bedroom images. OpenRouter can enforce zero-data-retention routing with `provider.zdr: true`. https://openrouter.ai/docs/guides/privacy/logging.md
- Storage estimates (my own arithmetic, with assumed sizes and bitrates):

| What | Assumption | Per day (16 h) | Per month |
| --- | --- | --- | --- |
| JPEG snapshot every 1 min | 640x360, about 40 KB | about 38 MB | about 1.2 GB |
| JPEG snapshot every 5 min | same | about 8 MB | about 0.23 GB |
| Continuous sub-stream video | 512 kbps H.264 | about 3.7 GB | about 110 GB |
| Continuous 1080p main stream | 2 Mbps | about 14 GB | about 430 GB |
| Derived log only | about 100 bytes per sample, 1/min | about 0.1 MB | about 3 MB |

- Frigate records continuously only if enabled (off by default). It keeps alerts and detections with pre/post capture (default 5 s), sets retention in days, and deletes the oldest files when disk runs low. https://docs.frigate.video/configuration/record
- Frigate on Pi: the docs name only the Pi 5, with a Hailo-8/8L AI HAT. CPU detection is "generally not recommended". The suggested host is an N100 mini PC. https://docs.frigate.video/frigate/hardware . Frigate brings object detection and NVR features this project doesn't need.
- Recommendation: store only the derived log (timestamp, labels, probabilities). Optionally keep a rolling 24 h of low-res snapshots for tuning, then delete them. Skip Frigate.

## 4. Cloud vision cost

Prices from the OpenRouter models API, fetched 2026-12-30 (https://openrouter.ai/api/v1/models), plus TypeSafe direct (https://docs.typesafe.ai/models.md).

Token cost per image differs by model:
- Claude counts 28x28 patches, `ceil(w/28) x ceil(h/28)`, so 512x288 is about 209 tokens. https://platform.claude.com/docs/en/build-with-claude/vision
- Gemini charges 258 tokens if both sides are 384 px or less. Larger images are tiled into 768x768 tiles at 258 each, so a 960x540 image is about 1,548 tokens. https://aistudio.google.com/docs/image-understanding
- Jev: unknown (not published).

So the table uses two scenarios. Scenario A is 500 input tokens (small image plus prompt), and scenario B is 1,600 input tokens (larger or tiled image). Both assume 50 output tokens. Frames per month at 16 h/day for 30 days are 28,800 at 1 min, 5,760 at 5 min and 1,920 at 15 min.

| Model | $/M in | $/M out | A: 1 min | A: 5 min | A: 15 min | B: 1 min | B: 5 min | B: 15 min |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| TypeSafe Jev 1.16 (direct) | 0.042 | 0 | $0.60 | $0.12 | $0.04 | $1.94 | $0.39 | $0.13 |
| qwen/qwen3.7-flash | 0.03 | 0.13 | $0.62 | $0.12 | $0.04 | $1.57 | $0.31 | $0.10 |
| mistralai/mistral-5-nano | 0.042 | 0.12 | $0.78 | $0.16 | $0.05 | $2.11 | $0.42 | $0.14 |
| anthropic/claude-haiku-5.5 | 0.10 | 0.50 | $2.16 | $0.43 | $0.14 | $5.33 | $1.07 | $0.36 |
| qwen/qwen3.8-flash | 0.15 | 0.47 | $2.84 | $0.57 | $0.19 | $7.59 | $1.52 | $0.51 |
| openai/gpt-5.6-luna | 0.20 | 1.20 | $4.61 | $0.92 | $0.31 | $10.94 | $2.19 | $0.73 |
| google/gemini-3.1-flash-lite | 0.25 | 1.50 | $5.76 | $1.15 | $0.38 | $13.68 | $2.74 | $0.91 |
| google/gemini-3.5-flash-lite | 0.30 | 2.50 | $7.92 | $1.58 | $0.53 | $17.42 | $3.48 | $1.16 |
| google/gemini-3.5-flash | 1.50 | 9.00 | $34.56 | $6.91 | $2.30 | $82.08 | $16.42 | $5.47 |

- The £2 budget is about $2.67. Any model under about $1 at the chosen interval leaves room for other services.
- OpenRouter adds a 5.5% fee ($0.80 minimum) on card credit purchases. Model prices are passed through with no markup. https://openrouter.ai/docs/faq.md . Buying $5 at a time costs $5.80, so the minimum fee dominates at this scale.
- Many models have a `:batch` variant at half price. That is not useful for near-real-time alerts.
- A motion gate (section 5) cuts these numbers further. An empty room sends no frames.

## 5. Lightweight on-device CV (non-LLM)

| Tool | What it is | Pi performance | Source |
| --- | --- | --- | --- |
| OpenCV background subtraction (MOG2/KNN) or frame diff | Classical CV, no neural net | Cheap. Fine at several fps on any Pi (not benchmarked here) | https://docs.opencv.org/4.x/d1/dc5/tutorial_background_subtraction.html |
| MediaPipe Pose Landmarker (lite/full/heavy) | Small neural net, 33 body keypoints | Lite about 5-6 fps on a Pi-based device (Seeed). Google ships a Pi example for 64-bit Pi OS | https://www.seeedstudio.com/blog/2024/01/12/pose-landmark-detection-on-raspberry-pi-powered-hmis-at-the-edge/ , https://github.com/google-ai-edge/mediapipe-samples/tree/main/examples/pose_landmarker/raspberry_pi , https://developers.google.com/edge/mediapipe/solutions/vision/pose_landmarker |
| Ultralytics YOLO26n (NCNN) | Small neural net, object/person detection, pose variants exist | About 67 ms/frame (about 15 fps) on Pi 5 CPU. YOLO11n about 85-94 ms. Ultralytics is AGPL-3.0 | https://docs.ultralytics.com/guides/raspberry-pi , https://community.ultralytics.com/t/raspberry-pi-5-crash-when-running-yolov11n-ncnn/1525 |
| Raspberry Pi AI HAT+ (Hailo-8L 13 TOPS, Hailo-8 26 TOPS) | NPU add-on, Pi 5 only | Offloads detection and pose | https://www.raspberrypi.com/documentation/accessories/ai-hat-plus.html |

- Gate design: run motion detection on every frame locally. Call cloud vision only when motion has changed since the last call, or on a slow heartbeat (for example every 15 min) to confirm "still in bed" or "still at desk".
- Decision for the user: OpenCV motion detection is not a model. MediaPipe and YOLO are local neural nets, though not LLMs. If "no local models" means no LLMs, they are allowed. If it means no ML on the Pi, physio rep counting gets much harder.
- Pi 4 numbers were not found. Expect them to be slower than Pi 5 (unverified).

## 6. Approach per use case

| Use case | Suggested approach | Cloud calls |
| --- | --- | --- |
| Presence and time in room | Motion gate plus a cloud Noul "person present" on change and a heartbeat. Log enter/exit events. Calendar and WiFi presence could supplement (see `wiz-and-presence.md`) | Low |
| Lying down too long | Cloud Choice "posture" (standing, sitting, lying) on change and a heartbeat. Code tracks the duration and alerts past a threshold. MediaPipe torso angle is a local alternative | Low |
| In room / WFH too long | Derived from the presence log plus activity labels (desk work). Thresholds live in code. No extra vision needed | None extra |
| Activity log (desk, gaming, phone, bed) | Cloud Choice over a fixed label set, with probabilities kept in the log. Jev's Choice/Noul types match this directly | Per gated frame |
| Physio exercise check | Option A: local MediaPipe Pose at 5+ fps, count reps from joint-angle peaks (for example knee or elbow angle crossing thresholds). Option B (no local ML): when a session starts, send a burst of frames (for example 1 every 2 s for 10 min, about 300 frames, about $0.01 on Jev or Qwen) and ask "doing exercise X?" per frame. Option B confirms the session happened but can't count reps reliably | Burst only (B) |
| "Washing out too long" | If it means laundry left in the machine, a bedroom camera can't see it. Use a smart plug with power monitoring to detect cycle end, then a reminder timer. If it means time in the bathroom, a camera there is a privacy problem, so use a door or motion sensor instead | None |

## Open questions / unverified

- Jev image token count per frame is unpublished. Send one test request and read `usage.input_tokens`.
- Jev image accuracy on indoor human-activity frames is untested. The only published evaluation is the bird feeder clip.
- Whether OpenRouter's `typesafe/jev-router` is billed the same as TypeSafe direct (OpenRouter lists the price as variable).
- The USD to GBP rate ($1 = £0.75) is assumed.
- MediaPipe Pose fps on a Pi 4 or Pi 5 specifically is not benchmarked in official docs.
- Blink local streaming was not checked against a primary source.
- Snapshot and bitrate sizes in the storage table are assumptions.
- Which camera and Pi model the user has.
- What "washing out too long" means.
