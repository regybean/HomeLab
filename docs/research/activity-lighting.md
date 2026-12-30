# Activity-driven lighting

Researched 2026-12-30. Builds on `wiz-and-presence.md` (UDP protocol, signing key, SpaceSense) and `hardware.md` section 6 (PS5 and WiZ). Not repeated here.

## Direct answers

1. **"TV sync" is the WiZ HDMI Sync Box** (or the camera-based Philips Smart Lighting Screen Sync kit). There is no PS5 API for lights; PS5 sync works by HDMI capture. The Sync Box is itself a WiZ device, and its four sync modes are scene IDs 201 to 204 (Cinematic, Vibrant, Rhythmic, Relaxation). pywizlight 0.6.7 supports them and HA bumped to 0.6.7 on 2026-11-25, so HA can start sync with `light.turn_on` + `effect: Cinematic` and stop it by picking a normal scene or turning off. Other bulbs need "Follow sync" (scene 205), which pywizlight does not support yet. Phone-mic music sync ("Rhythm", 1000) cannot be automated.
2. **Scenes.** 37 named scenes plus custom modes and sync modes (table below). HA exposes them as `effect`. Brightness, `rgbw_color`/`rgbww_color` and `color_temp_kelvin` work. HA `transition` is ignored by the WiZ integration. Signed `setPilot` is needed on new firmware (HA signing key field merged 2026-12-30, not released yet).
3. **Gaming detection without camera.** Best local signal: the Sync Box's own scene ID (if auto-start on HDMI signal is on, sync active means the PS5 is outputting video). Then ps5-mqtt (local, awake/standby). Then PSN integration (cloud, 30 s, `playing` when a title runs). Google TV `androidtv_remote` gives on/off and foreground app only. Camera decides "chilling" vs "gaming" when the PS5 is off or ambiguous.
4. **HA design.** `input_select.room_activity` (written by the Python service), `input_boolean.auto_lights`, `timer.lights_override`, `input_boolean.night_dim`. Detect manual changes from the state `context` (user_id set = HA UI; no parent and no user = WiZ app, remote, SpaceSense or the bulb). Night dim as a time-pattern automation that computes the target from the clock (idempotent). Colour rotation as a time-pattern automation using `| random`.

## 1. What WiZ "TV sync" is

### Options

| Option | What it is | Programmatic start/stop |
|---|---|---|
| WiZ HDMI Sync Box with TV backlight | HDMI 2.0 box between source and TV, drives its strip plus any colour WiZ bulbs in the "Sync Zone" | Yes, local UDP. Modes are scene IDs 201 to 204. HA via `effect` (pywizlight 0.6.7+) |
| Philips Smart Lighting Screen Sync (WiZ) | Camera kit on the TV edge, WiZ only, sold through retailers | Same sync modes in WiZ FAQ; scene IDs assumed the same (unverified) |
| WiZ app music sync ("Rhythm", scene 1000) | Phone mic drives bulbs | No. HA sends an empty pilot for Rhythm; needs the phone app open |
| Phone camera screen sync | Not found in WiZ docs | Treat as not existing |
| PS5 native link | Not found; PS5 has no smart light API | n/a |

Sources:
- Sync Box section of WiZ FAQ, including voice and switch control: https://faq.wizconnected.com/hc/en/7-wiz-v2/section/185-tv-sync-with-hdmi-sync-box
- Start, stop or change sync mode by voice: set the sync device to a mode, set other Sync Zone lights to "Follow sync", save as a WiZ scene, then say the scene name to Google Home or Alexa. https://faq.wizconnected.com/hc/en/7-wiz-v2/faq/1069-can-i-start-tv-sync-using-voice-control/
- Same scene can go on a WiZ remote or dial button. https://faq.wizconnected.com/hc/en/7-wiz-v2/faq/1083-can-i-start-tv-sync-using-a-switch-or-remote-control/
- Extra lights must be colour, Wi-Fi + Bluetooth, firmware 1.34.0+, same SSID, and positioned in the app's TV area; unpositioned lights stay warm white. https://faq.wizconnected.com/hc/en/7-wiz-v2/faq/1068-can-i-link-more-lights-to-the-hdmi-sync-box and https://faq.wizconnected.com/hc/en/7-wiz-v2/faq/1083-why-are-the-lights-i-ve-added-in-the-tv-area-not-syncing-correctly
- HDMI 2.0, 4K60, reads the HDMI signal, auto-start when the source has signal. https://www.signify.com/en-gb/our-company/news/press-releases/2025/20250429-unleash-colors-from-your-tv-screen-with-new-wiz-sync-box
- Screen Sync kit is WiZ only and sold via retailers (IFA 2026 report, secondary). https://www.netzwelt.de/news/258414-angriff-govee-philips-bringt-ambilight-nachruestset-90-euro-hue-nutzer-gibt-haken.html

### Local control of the Sync Box

- Sync Box reports as a WiZ light module (`ESP27_MHORGB_01`). Its `getModelConfig` carries `syncboxIfaces`, `syncboxTvSize`, and on firmware 1.39.1 `syncboxAlgos: {"201":..,"202":..,"203":..,"204":..}`. https://github.com/sbidy/pywizlight/issues/187
- pywizlight PR #218 (commit 2c201960, 2026-10-26) adds scenes 201 Cinematic, 202 Vibrant, 203 Rhythmic, 204 Relaxation. Tested on real hardware: set via `setPilot` `sceneId`, read back via `getPilot`. "Selecting a normal lighting scene returns the box to regular lighting." Visual sync not tested. "Follow-sync scene 205 and other sync-box settings are outside this PR." https://github.com/sbidy/pywizlight/pull/218
- Released in pywizlight 0.6.7 (2026-11-04). https://pypi.org/project/pywizlight/
- HA bumped to 0.6.7 in PR #194309, merged 2026-11-25. Likely in HA 2026.12 (unverified). https://github.com/home-assistant/core/pull/194309 . HA effect list comes from `getSupportedScenes()`, so the Sync Box entity should list the four modes. https://raw.githubusercontent.com/home-assistant/core/dev/homeassistant/components/wiz/light.py
- Bulbs in the Sync Zone: "Follow sync" is scene 205 per the PR note. pywizlight rejects unknown scene IDs, so HA cannot set it. Options: (a) for gaming you want room bulbs off anyway, so just turn them off and only start the box; (b) send raw signed `setPilot {"sceneId":205}` from the Python service (unverified); (c) a WiZ app scene is not callable locally.

### Gaming action in HA

```yaml
- action: light.turn_off
  target: { entity_id: [light.corner, light.bedside] }
- action: light.turn_on
  target: { entity_id: light.tv_sync_box }
  data: { effect: Cinematic }
```

If the Sync Box auto-starts on HDMI signal, HA may only need to turn the other bulbs off. Watch for the box's own scene change as a signal (section 3).

## 2. WiZ scenes and light control

### Scene IDs (pywizlight `scenes.py`)

| ID | Name | ID | Name | ID | Name |
|---|---|---|---|---|---|
| 1 | Ocean | 14 | Night light | 27 | Christmas |
| 2 | Romance | 15 | Focus | 28 | Halloween |
| 3 | Sunset | 16 | Relax | 29 | Candlelight |
| 4 | Party | 17 | True colors | 30 | Golden white |
| 5 | Fireplace | 18 | TV time | 31 | Pulse |
| 6 | Cozy | 19 | Plantgrowth | 32 | Steampunk |
| 7 | Forest | 20 | Spring | 33 | Diwali |
| 8 | Pastel colors | 21 | Summer | 34 | White |
| 9 | Wake-up | 22 | Fall | 35 | Alarm |
| 10 | Bedtime | 23 | Deep dive | 36 | Snowy sky |
| 11 | Warm white | 24 | Jungle | 40 | Dim-to-warm |
| 12 | Daylight | 25 | Mojito | 1000 | Rhythm (app) |
| 13 | Cool white | 26 | Club | 256 to 265 | Custom Mode 1 to 10 |

Sync Box only: 201 Cinematic, 202 Vibrant, 203 Rhythmic, 204 Relaxation.

- Tunable-white bulbs only get scenes 6, 9 to 16, 18, 29 to 33, 35, 40. Dimmable-white get 9, 10, 14, 29, 31, 32, 34, 35. RGB gets everything except sync modes. https://raw.githubusercontent.com/sbidy/pywizlight/master/pywizlight/scenes.py
- Good "chill" candidates: Relax (16), Cozy (6), Fireplace (5), Sunset (3), Candlelight (29), Ocean (1), Forest (7), TV time (18). Several are animated; speed is an HA `number` entity, only present when the scene allows it. https://www.home-assistant.io/integrations/wiz/

### HA control

- Effects: entity supports `LightEntityFeature.EFFECT`; `effect_list` from the bulb class. `light.turn_on` with `effect: Relax` plus optional `brightness`. https://raw.githubusercontent.com/home-assistant/core/dev/homeassistant/components/wiz/light.py
- Colour: `rgbw_color` or `rgbww_color` (depends on white channels), `color_temp_kelvin`, `brightness`. HA converts `rgb_color`/`hs_color` to the supported mode (standard HA light behaviour).
- **No transition.** The WiZ entity does not declare `LightEntityFeature.TRANSITION` and its pilot builder never reads `transition`. Same source as above. Fade must be done by stepping.
- Brightness goes to the bulb as whole percent (`dimming`, min 1). Some bulbs report `minDimLevel: 10`. https://raw.githubusercontent.com/sbidy/pywizlight/master/pywizlight/bulb.py and https://github.com/sbidy/pywizlight/issues/187
- Effect speed 10 to 200 (`speed`). Same bulb.py.
- Signed `setPilot` on new firmware: see `wiz-and-presence.md`. HA signing key field: https://github.com/home-assistant/core/pull/199026 (merged 2026-12-30).

## 3. Detecting gaming

| Signal | Local? | Latency | What it tells you | Source |
|---|---|---|---|---|
| Sync Box scene (201 to 204 vs normal) | Yes, push | Seconds | HDMI source has signal (if auto-start on) | pywizlight PR #218, Signify press release |
| ps5-mqtt | Yes | Fast (claimed faster than PS4 integration) | PS5 awake / rest mode, wake/standby control, PSN activity match | https://github.com/FunkeyFlo/ps5-mqtt |
| HA PlayStation Network | No, cloud poll 30 s | 30 s+ | `media_player` = `playing` when a title is running, `on` at home screen, else `off`; Now playing sensor | https://www.home-assistant.io/integrations/playstation_network/ and https://raw.githubusercontent.com/home-assistant/core/dev/homeassistant/components/playstation_network/media_player.py |
| Google TV `androidtv_remote` | Yes | Push | TV on/off, foreground app (`current_activity` on remote entity); no playback state | https://www.home-assistant.io/integrations/androidtv_remote/ |
| Camera label | Yes | Your loop | Person posture/activity | camera-and-vision.md |

Notes:
- PSN: NPSSO token lasts 2 months; logging out of playstation.com kills it. Active state only for last used device. Streaming apps on PS5 likely also count as `playing` (unverified); keep a small deny list of non-game titles (Netflix, YouTube).
- ps5-mqtt: active (v1.9.14, 2026-12-28). Needs an MQTT broker (Mosquitto container) and Remote Play enabled on the PS5. Docker guide exists for HA Container. Wake from fully off not possible, only rest mode.
- `androidtv_remote`: no HDMI input reporting documented. Whether `current_activity` shows a recognisable input app when the TV is on the PS5 input is unverified (only relevant if the Google TV is the TV itself).

### Suggested decision rule

- `gaming` if PSN `playing` and title not in deny list, or (PS5 awake via ps5-mqtt and camera says `gaming` or `chilling`).
- `chilling` if person present, camera says `chilling`, and PS5 off/rest.
- Hysteresis: require the new label stable for 2 min before switching lighting; leave `gaming` only after PS5 rest/off for 5 min. Stops flapping when you stand up.
- Fallback when PSN token expires: ps5-mqtt plus Sync Box state still work locally.

## 4. HA design: activity lighting with manual override

### Helpers

- `input_select.room_activity`: gaming, chilling, desk_work, lying, sleeping, physio, absent. Set by the Python service through the HA REST API (or the service drives lights itself; pick one owner).
- `input_boolean.auto_lights`: on = automations may touch lights.
- `timer.lights_override`: e.g. 2 h; on finish, turn `auto_lights` back on.
- `input_boolean.night_dim`: user toggle for the 23:00 to 02:00 dim (voice/dashboard).

### Detecting manual changes

- State `context`: `user_id` is set when a user started the change, `None` for automations; follow `parent_id` to trace chains. https://www.home-assistant.io/docs/configuration/state_object/
- Community heuristic: `user_id` set = dashboard/app; `parent_id` set = automation; both empty = physical or device side (here: WiZ app, WiZmote, SpaceSense rule, Sync Box auto-start). https://community.home-assistant.io/t/triggering-when-a-light-is-turned-on-manually/828926/9 . Reported as not fully reliable. https://community.home-assistant.io/t/determine-if-switch-was-turned-on-by-human-or-ha-reliably/339865
- WiZ catch: state updates arrive by local push. HA keeps the service call context on an entity for 5 s (`CONTEXT_RECENT_TIME_SECONDS = 5`); a push arriving later carries a fresh empty context and looks "manual". https://raw.githubusercontent.com/home-assistant/core/dev/homeassistant/helpers/entity.py . Mitigate: trigger only on real changes (`state`, `brightness`, `effect`), and ignore changes within ~10 s of the last automation command (store a timestamp in an `input_datetime`).

```yaml
triggers:
  - trigger: state
    entity_id: [light.tv, light.corner, light.bedside]
conditions:
  - condition: template
    value_template: >
      {{ trigger.to_state.context.user_id is not none
         or (trigger.to_state.context.parent_id is none
             and (now() - states('input_datetime.lights_last_auto') | as_datetime | as_local).total_seconds() > 10) }}
actions:
  - action: input_boolean.turn_off
    target: { entity_id: input_boolean.auto_lights }
  - action: timer.start
    target: { entity_id: timer.lights_override }
```

Also re-enable `auto_lights` when `room_activity` goes to `absent` (fresh start next time).

### Activity to lights

- One automation, trigger on `room_activity` change (with `for: "00:02:00"`), condition `auto_lights` on, `choose:` per activity. Every branch first sets `input_datetime.lights_last_auto` to now.
- `gaming`: section 1 snippet.
- `chilling`: set a random scene, then rotation below.
- `absent` for 30 min: `light.turn_off` all room lights. Use `for: "00:30:00"` on the trigger.

### Random colour rotation

- `random` picks from a list each evaluation; `shuffle` also exists. https://www.home-assistant.io/template-functions/random/ and https://www.home-assistant.io/template-functions/shuffle/

```yaml
triggers:
  - trigger: time_pattern
    minutes: "/15"
conditions:
  - condition: state
    entity_id: input_select.room_activity
    state: chilling
  - condition: state
    entity_id: input_boolean.auto_lights
    state: "on"
actions:
  - action: light.turn_on
    target: { entity_id: [light.tv, light.corner] }
    data:
      effect: "{{ ['Relax', 'Cozy', 'Fireplace', 'Sunset', 'Candlelight'] | random }}"
```

For static colours, swap `effect` for `rgb_color: "{{ [[255,120,40],[200,80,160],[60,90,255]] | random }}"`. No fade between picks (no transition support).

### Night dim 23:00 to 02:00

- Make it stateless: every 5 min compute the target brightness from the clock, so restarts and missed runs self-correct. WiZ ignores `transition`, so 5 min steps of ~3% are the fade.

```yaml
triggers:
  - trigger: time_pattern
    minutes: "/5"
conditions:
  - condition: time
    after: "23:00:00"
    before: "02:00:00"   # HA time condition handles crossing midnight
  - condition: state
    entity_id: [input_boolean.night_dim, input_boolean.auto_lights]
    state: "on"
  - condition: template
    value_template: "{{ states('input_select.room_activity') not in ['absent', 'gaming'] }}"
actions:
  - variables:
      mins: "{{ ((now() - today_at('23:00')).total_seconds() / 60) % 1440 }}"
      pct: "{{ [100 - (mins / 180 * 90), 10] | max | int }}"
  - action: light.turn_on
    target: { entity_id: [light.tv, light.corner, light.bedside] }
    data: { brightness_pct: "{{ pct }}" }
```

- At 02:00: off, or leave at minimum, per preference. Turning `night_dim` off stops it immediately; a manual change pauses it via `auto_lights`.
- Brightness with a scene: send `brightness_pct` alone and the scene stays (pywizlight sends `dimming` only). Unverified on animated scenes.

## Open questions / unverified

- Does the user own a Sync Box, the Screen Sync camera kit, or something else? Check the WiZ app device list.
- Which HA release first ships pywizlight 0.6.7 (likely 2026.12). Does the Sync Box entity actually list Cinematic etc. in `effect_list`?
- Scene 205 "Follow sync" for room bulbs: not supported by pywizlight; raw UDP untested.
- Whether the Screen Sync kit uses the same scene IDs 201 to 204.
- Whether PS5 streaming apps show as `playing` in the PSN integration.
- Whether `androidtv_remote` shows anything useful when the TV is on the PS5 HDMI input.
- WiZ push timing vs the 5 s context window: how often false "manual" detections happen in practice.
- ps5-mqtt detection method (assumed local DDP) and exact entity names.
- Whether sending brightness alone keeps animated scenes running.
