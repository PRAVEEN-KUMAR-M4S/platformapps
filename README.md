# Platform Code Lab

Two things in one app:

1. **Calls** — the main product: accounts, audio/video calling with ZEGOCLOUD, and call
   history, backed by the FastAPI service described in the backend README.
2. **Lessons** — the original teaching lab for **Dart <-> native platform code**. Level 1 is
   written for both platforms (Kotlin and Swift); Levels 2 and 3 are Android-only, for the
   reasons given below.

Both live in the signed-in shell as tabs (Calls · Lessons · Account). The lessons are also
reachable signed out, because teaching material should not need an account.

## Run it

```bash
flutter pub get
flutter run            # Android device/emulator or iOS device/simulator
```

Native code is compiled: after editing `MainActivity.kt`, anything in `sensors/` or
`call/`, or `AppDelegate.swift` do a full stop and `flutter run` again. Hot reload only
ships Dart.

> iOS needs macOS + Xcode. On Windows you can run every lesson on Android; the Level 1
> Swift side is written to match but cannot be built here.

## Main app: accounts and calls

```
signup / login  ->  access + refresh JWT  ->  create call  ->  accept  ->  ZEGO room
                                                              |
                                                    history + push + in-call UI
```

### Configuration

All settings arrive at build time as `--dart-define` values. They live in
`dart_defines.json`, which is git-ignored, so the ids and the machine's address never
enter version control:

```bash
cp dart_defines.example.json dart_defines.json   # once, then edit it
flutter run --dart-define-from-file=dart_defines.json
```

```json
{
  "API_BASE_URL": "http://10.0.2.2:8000",
  "ZEGO_APP_ID": "123456789",
  "ZEGO_APP_SIGN": ""
}
```

`dart_defines.example.json` is the committed template and keeps empty secrets. A single
`--dart-define=KEY=value` on the command line still works and wins over the file, which is
handy for a one-off run against another machine. Both `flutter run` and
`flutter build apk` accept `--dart-define-from-file`; rebuilding with a changed file is
required because the values are compile-time constants.

| Define | Default | Notes |
| --- | --- | --- |
| `API_BASE_URL` | `http://10.0.2.2:8000` | `10.0.2.2` is the Android emulator's alias for the host. A real phone cannot use it: use the machine's LAN IP, or the USB tunnel below. |
| `ZEGO_APP_ID` | unset | Without it the call screen still creates/accepts calls on the backend but carries no media — it says so on screen. |
| `ZEGO_APP_SIGN` | unset | Only for legacy AppSign auth. With Token auth (what the backend's token04 minting implies) leave it empty; passing it makes the SDK ignore the room token. |

`android:usesCleartextTraffic="true"` is set in the manifest so a plain `http://`
development backend works. Remove it, or move to a network-security config, before
shipping anything that talks to a real domain.

### Endpoints used

| Call | What the app needs back |
| --- | --- |
| `POST /api/v1/auth/signup`, `POST /api/v1/auth/login` | token pair (`access_token`, `refresh_token`) |
| `POST /api/v1/auth/refresh` | a new access token; called once automatically on a 401 |
| `GET /api/v1/auth/me` | `id`, `email`, optional `full_name` |
| `PUT /api/v1/auth/password` | 2xx |
| `POST /api/v1/calls` | the call plus **`room_id` and `token`** for the caller |
| `POST /api/v1/calls/{id}/accept` | the call plus the callee's own `token` |
| `POST /api/v1/calls/{id}/decline`, `/end` | 2xx (a body is optional) |
| `GET /api/v1/calls/{id}`, `GET /api/v1/calls` | one call / a list (bare array, or `calls`/`items`/`results`/`data`) |
| `POST /api/v1/notifications/devices` | 2xx |

The client parses camelCase and snake_case aliases for every field (`call_id`/`callId`,
`zego_token`/`token`, …) because it is written against the documented contract rather
than a checked-in schema. If the server renames a field, add the alias in
`lib/models/server_call.dart`; the UI does not change.

### Where the code lives

```
lib/
├── core/
│   ├── api_config.dart        dart_defines.json reading, ZEGO settings
│   ├── api_client.dart        JSON, bearer token, one refresh-and-retry per 401
│   ├── token_store.dart       token pair + response parsing
│   └── app_services.dart      the object graph (no DI package) + AppScope
├── models/
│   ├── app_user.dart          /auth/me
│   └── server_call.dart       the backend's call record (not the native lesson model)
├── services/
│   ├── auth_service.dart      signup / login / me / password / logout
│   ├── calls_service.dart     create / accept / decline / end / get / history
│   ├── device_service.dart    FCM token registration
│   ├── push_service.dart      Firebase init, foreground + tapped pushes
│   ├── zego_service.dart      engine, room join, publish, preview, Mute/camera
│   └── media_permission_service.dart   CAMERA + RECORD_AUDIO over a MethodChannel
├── state/session_controller.dart       the only writer of the token store
└── screens/
    ├── auth/                  welcome, login, signup
    ├── calls/                 calls home (start, incoming, history) + live call
    ├── lessons/lessons_screen.dart     the lab, unchanged
    └── account/               profile, password, device, sign out
```

### How a call is carried

- The backend mints a **token04 scoped to one room**; the app never holds `ZEGO_SERVER_SECRET`.
- Both sides derive the peer's stream name from the call id: `call_<callId>_<userId>`, so
  neither has to tell the other what it published.
- One published stream carries audio and video. An audio-only call still publishes; only
  preview and the video track are skipped.
- Hanging up ends the call on the server **and** leaves the room. Leaving is what releases
  the camera and microphone.
- Incoming calls are visible in two ways: the backend's FCM push (foreground banner or
  tapped notification) and the polling/refresh of the call list. Push is best-effort — a
  phone without Play Services still gets calls while the app is open.

### Getting a phone to the backend

A USB-connected phone does not need the LAN at all, and this is the setup that
survives firewalls and Wi-Fi client isolation:

```bash
adb reverse tcp:8000 tcp:8000      # phone's 127.0.0.1:8000 -> this PC's :8000
```

Then set `API_BASE_URL` to `http://127.0.0.1:8000` in `dart_defines.json` and
rebuild. `adb reverse` is lost on unplug or reboot — run it again. To reach the
server over Wi-Fi instead, uvicorn must listen on all interfaces
(`uvicorn app.app:app --host 0.0.0.0 --port 8000`) **and** Windows Firewall must
allow inbound TCP 8000 for `python.exe`.

### If nothing happens when you tap Create account

Open the `flutter run` console. Every request prints as `-> POST <url>` and its
result as `<- 401 <url>` (or `<- FAILED ...` when it never left the phone):

- **No `->` line at all** — the form did not validate, or the button was still
  disabled from a previous tap.
- **`<- FAILED` / `Cannot reach the API`** — the phone cannot see the PC. Run
  `adb reverse` as above, or fix the LAN IP and firewall. Check from the phone
  itself with `adb shell curl -s -o /dev/null -w '%{http_code}' <url>/api/v1/auth/me`
  (401 is a *good* answer: the server is reachable).
- **`<- 422`** — FastAPI rejected the body; the status line above it names the
  field.

### Testing it on two devices

1. Start the backend: `uvicorn app.app:app --reload` (see the backend README).
2. Run the app on two devices with `API_BASE_URL` pointing at the machine, sign up two
   accounts.
3. Copy device A's **user id** (Calls tab → copy icon) into device B's *Callee user id*.
4. Device B creates the call; device A pulls to refresh (or taps the push) and accepts.
5. Video should appear both ways within a second or two; the microphone button must mute
   only that device.
6. End on either side. Both return to the list, and the history shows `ended`.

### Known limits

- Android is the tested target. ZEGO builds for iOS, but nothing here was built or run on
  an Apple device, and the media-permission channel answers `true` there instead of asking.
- A push that arrives while the app is **force-stopped** shows the backend's notification but
  cannot be turned into an in-app call screen without a native notification handler.
  Incoming call UI for a cold app is the Level 3 lesson, not this feature.
- No call ringtone, no audio-focus management, no CallKit/ConnectionService integration:
  ZEGO routes call audio, but the app does not claim to be the system dialer.
- Call history trusts the server's ordering and pagination; there is no infinite scroll.

## Structure

```
lib/
├── main.dart                     runApp only
├── app.dart                      MaterialApp + theme + auth gate
├── lesson_catalog.dart           the roadmap (single source of truth)
├── core/                         API client, tokens, config (main app)
├── state/session_controller.dart who is signed in
├── screens/                      auth, calls, lessons, account (main app)
├── models/
│   ├── lesson.dart
│   ├── sensor_models.dart        readings, accuracy, per-sensor info
│   └── call_models.dart          Dart mirror of the native call state
├── services/                     ONE service class per channel
│   ├── lesson01_platform_version_service.dart
│   ├── lesson02_math_service.dart
│   ├── lesson03_device_info_service.dart
│   ├── lesson04_error_service.dart
│   ├── sensor_service.dart       1 MethodChannel + 6 EventChannels (Level 2)
│   └── call_platform_service.dart   MethodChannel + EventChannel for Level 3
├── lessons/                      one screen per lesson
│   ├── lesson_01_platform_version.dart … lesson_04_error_handling.dart
│   ├── lesson_05_sensor_monitor.dart … lesson_11_light_meter.dart   (Level 2)
│   └── lesson13_…lesson17 (Level 3)
├── lessons/lessons_screen.dart   the tab that lists the catalog
└── widgets/
    ├── lesson_scaffold.dart      shared frame + How it works / Mistakes / Try it
    └── output_card.dart          monospace result area

android/app/src/main/kotlin/com/example/platform_code_lab/
├── MainActivity.kt               channels for lessons 1-4, calls SensorChannels + CallChannels, MediaPermissions
├── media/MediaPermissions.kt     CAMERA + RECORD_AUDIO runtime request (main app)
├── sensors/                      Level 2
│   ├── SensorChannels.kt         1 MethodChannel, registers the 6 EventChannels
│   ├── SensorStreams.kt          one StreamHandler per sensor shape
│   └── StepCounter.kt            daily count in SharedPreferences
└── call/                         Level 3, Android only
    ├── CallChannels.kt           MethodChannel + EventChannel
    ├── CallSession.kt            the data every screen renders
    ├── CallService.kt            foreground service: ringtone, timeout, state machine
    ├── CallNotifications.kt      channels + full-screen intent
    ├── CallActionReceiver.kt     Answer / Decline / End from the notification
    ├── CallActivity.kt           the native call screen (over the keyguard)
    ├── CallBridge.kt             state + buffered events for Dart
    └── CallPrefs.kt              survives process death

android/app/src/main/res/
├── layout/activity_call.xml      ringing screen
├── layout/activity_in_call.xml   in-call screen
├── values/themes_call.xml        CallTheme (framework theme, no AppCompat)
└── values/call_colors.xml

ios/Runner/AppDelegate.swift
```

Channel names all follow `<reverse-domain>/<feature>`:

| Lesson | Channel |
| --- | --- |
| 1 | `lab.platform_code_lab/lesson_01` |
| 2 | `lab.platform_code_lab/lesson_02` |
| 3 | `lab.platform_code_lab/lesson_03` |
| 4 | `lab.platform_code_lab/lesson_04` |
| 5-11 | `lab.platform_code_lab/sensors` (questions) + `lab.platform_code_lab/sensors/{accelerometer,gyroscope,magnetometer,light,proximity,step}` (streams) |
| 13-17 | `lab.platform_code_lab/call` (commands) + `lab.platform_code_lab/call_events` (state) |

## Roadmap

**Level 1 · Basics**

1. MethodChannel, no arguments — `getPlatformVersion()` returns a String.
2. MethodChannel with arguments — Map in, Map out, real type mapping.
3. Native device info — battery, model, OS version, app version.
4. Error handling — `result.error`, `notImplemented`, `PlatformException`, `MissingPluginException`.

**Level 2 · Intermediate**

5. Live sensor monitor — accelerometer + gyroscope, availability, start/stop.
6. Digital spirit level — gravity into roll/pitch, moving bubble, 1° tolerance.
7. Shake detection — vector magnitude, threshold, hysteresis, counter.
8. Digital compass — magnetometer + accelerometer, tilt compensation, needle.
9. Step counter — `TYPE_STEP_COUNTER`, `ACTIVITY_RECOGNITION`, persisted daily count.
10. Proximity sensor — on-change events, near/far, simulated screen off.
11. Ambient light meter — lux, log gauge, thresholds, theme follows the light.
12. Platform views — `AndroidView` / `UiKitView` *(not built yet)*.

Still on the backlog for this level: `BasicMessageChannel`, moving work off the platform
thread, `Pigeon`, native -> Dart calls with `setMethodCallHandler`, and the small native
APIs (share sheet, haptics, dialer).

**Level 3 · Native call screen (Android only)**

13. Native call screen over the keyguard — `showWhenLocked`, `turnScreenOn`, launched from Dart.
14. Full-screen intent notification — `setFullScreenIntent`, Android 14 special access, heads-up fallback.
15. Foreground service — `phoneCall` type, ringtone, audio focus, 45 s timeout.
16. Cold start and the event bridge — prefs + buffered `EventChannel` while Dart is not running.
17. In-call screen and Flutter hand-off — one call, native owner, Flutter renderer.

## Level 2 · one architecture, seven sensors

```
Dart                                Kotlin
----                                ------
availability()          ------>     getDefaultSensor(type) != null   (MethodChannel)
sensor.accelerometer()  ------>     onListen  -> registerListener
  .listen((r) => ...)                   sensor events -> sink.success(map)
subscription.cancel()   ------>     onCancel  -> unregisterListener
```

Everything that needs interpreting — angles, heading, thresholds, lux categories — is
ordinary Dart on top of plain numbers. That split is deliberate:

- **Native owns the hardware**: registration, sample rate, accuracy, the permission.
- **Dart owns the meaning**: a spirit level is `atan2`, not a new platform API.
- **No polling**: EventChannel is the one-way street; a `Timer` calling a MethodChannel
  is the mistake this level exists to prevent.

Sample rates are `SENSOR_DELAY_GAME` (~50 Hz) for motion and `SENSOR_DELAY_NORMAL` for
light, proximity and steps. Lesson 5 prints the *measured* rate next to the requested one,
because the hardware and the channel both cap it.

### Permissions

| Permission | Lesson | Why |
| --- | --- | --- |
| `ACTIVITY_RECOGNITION` | 9 | runtime permission from Android 10; without it `TYPE_STEP_COUNTER` registers and then sends nothing |

The other five sensors need no permission at all. Stage-fright warning: on Android 12+
there is no "sensors" permission group — a sensor either exists or it does not.

### Testing it

1. `flutter run` on a **real device** (emulators have no step counter and usually no
   proximity or light sensor; the "missing sensor" chips are the lesson there).
2. Lesson 5: press Start, tilt the phone, watch the trace and the measured event rate.
3. Lesson 6: lay the phone on a table, press *Zero here*, then lift one edge.
4. Lesson 7: shake once, hard. The counter must move by exactly 1.
5. Lesson 8: walk outside, move in a figure 8, compare the needle with a real compass.
6. Lesson 9: grant the permission, walk 20 steps, then kill and reopen the app — the
   daily total survives because it lives in `SharedPreferences`, not in Dart.
7. Lesson 10: cover the top bezel with your hand; the simulated screen goes black.
8. Lesson 11: cover the sensor, then point the phone at a lamp; the screen theme follows.

### Known limits

- Every sensor value is device-specific. Accuracy, ranges and battery cost differ enough
  that a threshold tuned on one phone may not work on another — print the numbers first.
- Level 2 is Kotlin only. The iOS counterpart (`CMMotionManager`, `CMPedometer`,
  `UIScreen.brightness`) is a real exercise, but it cannot be built or tested here, and
  unverified Swift in a teaching repo is worse than an honest gap.
- The ambient light lesson switches a *local* theme, not the app theme: a sensor should
  not silently repaint the whole lab.

## Why Level 3 has no iOS half

An incoming-call screen that appears while the app is terminated or locked cannot be a
Flutter widget: the engine takes 1-2 s to boot and only draws inside its own Activity. On
Android you own that screen — a native `Activity` started by a full-screen intent. On iOS
the platform owns it: PushKit VoIP pushes must be reported to CallKit, and **CallKit draws
the incoming-call UI**. You can customise the in-app screen after answering, not the ringing
screen. So there is no Swift counterpart for lessons 13-17, and pretending otherwise would
teach the wrong thing.

## Level 3 pipeline (Android)

```
incoming call (FCM push, socket, or the lesson's debug button)
        |
        v
CallService.start()  ->  startForeground(phoneCall type, incoming notification)
        |                        ringtone + vibration + audio focus + 45 s timeout
        v
notification with setFullScreenIntent(CallActivity, true)
        |
        +-- device locked/off --> system launches CallActivity over the keyguard
        +-- device unlocked   --> heads-up banner (system behaviour, not a bug)
        |
        v
Answer / Decline  ->  CallActionReceiver  ->  CallService
        |                                        |
        |                                        +--> CallBridge -> EventChannel -> Dart
        v
CallActivity swaps to activity_in_call.xml  (ACTIVE, elapsed timer)
```

Permissions that matter (all declared in `AndroidManifest.xml`):

| Permission | Why |
| --- | --- |
| `USE_FULL_SCREEN_INTENT` | turns the notification into the call screen; Android 14+ special access |
| `POST_NOTIFICATIONS` | runtime permission on API 33+ |
| `FOREGROUND_SERVICE` + `FOREGROUND_SERVICE_PHONE_CALL` | required by `foregroundServiceType="phoneCall"` |
| `MANAGE_OWN_CALLS` | the other half of the `phoneCall` requirement |
| `WAKE_LOCK` | ringtone survives the screen turning off |
| `VIBRATE` | ringing pattern |
| `DISABLE_KEYGUARD` | dismiss the keyguard instead of asking for a swipe |

### Testing it

1. `flutter run` on Android (full restart after any Kotlin edit).
2. Lesson 13: lock the device, then tap *Show the native call screen*. The screen must appear
   over the keyguard with no swipe. Unlock and use it to see the in-call layout.
3. Lesson 14: check the permission card first. Send the call **locked** (screen appears) and
   then **unlocked** (heads-up banner only). Revoke *full screen intents* in
   Settings → Special app access to see the degraded path.
4. Lesson 15: start a call, then swipe the app from recents. The ringtone and notification
   continue, because the service — not the Activity — owns the call.
5. Lesson 16: send a call, answer it from the notification, then open the app. The buffered
   events and the pending snapshot describe what happened while Dart did not exist.
6. Lesson 17: answer, then *Open in app* on the native screen. Flutter renders the same call
   from the native state instead of keeping its own copy.

`adb shell dumpsys activity services | grep CallService` shows whether the service is still
alive; `adb shell dumpsys notification --noredact` shows the posted notification and whether
a full-screen intent is attached.

### Known limits

- Unlocked devices never get a full takeover without `SYSTEM_ALERT_WINDOW` (overlay), which
  needs a Play policy review. This lab does not use it.
- Force-stopped apps receive nothing: no push, no notification, no screen.
- OEM battery managers (Xiaomi, Oppo, Samsung) can block foreground services or full-screen
  intents. Test on a real device; an emulator passing is not evidence.
- Mute and speaker on the native in-call screen change labels only — there is no media
  stream in this lab. Real audio routing is what a self-managed `ConnectionService`
  (Telecom) buys you, and it is deliberately out of scope here.
