# Platform Code Lab

A Flutter app whose only purpose is to teach **Dart <-> native platform code** through
small, runnable lessons. Level 1 is written for both platforms (Kotlin and Swift);
Levels 2 and 3 are Android-only, for the reasons given below.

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

## Structure

```
lib/
├── main.dart                     runApp only
├── app.dart                      MaterialApp + theme
├── home_screen.dart              lesson list, grouped by level
├── lesson_catalog.dart           the roadmap (single source of truth)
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
└── widgets/
    ├── lesson_scaffold.dart      shared frame + How it works / Mistakes / Try it
    └── output_card.dart          monospace result area

android/app/src/main/kotlin/com/example/platform_code_lab/
├── MainActivity.kt               channels for lessons 1-4, calls SensorChannels + CallChannels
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
