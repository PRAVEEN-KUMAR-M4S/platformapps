# Platform Code Lab

A Flutter app whose only purpose is to teach **Dart <-> native platform code** through
small, runnable lessons. Android is Kotlin, iOS is Swift, and every lesson exists on both
platforms — except Level 3, which is Android-only by nature (see below).

## Run it

```bash
flutter pub get
flutter run            # Android device/emulator or iOS device/simulator
```

Native code is compiled: after editing `MainActivity.kt`, anything in `call/`, or
`AppDelegate.swift` do a full stop and `flutter run` again. Hot reload only ships Dart.

> iOS needs macOS + Xcode. On Windows you can run every lesson on Android; the Swift side
> is written to match but cannot be built here.

## Structure

```
lib/
├── main.dart                     runApp only
├── app.dart                      MaterialApp + theme
├── home_screen.dart              lesson list, grouped by level
├── lesson_catalog.dart           the roadmap (single source of truth)
├── models/
│   ├── lesson.dart
│   └── call_models.dart          Dart mirror of the native call state
├── services/                     ONE service class per channel
│   ├── lesson01_platform_version_service.dart
│   ├── lesson02_math_service.dart
│   ├── lesson03_device_info_service.dart
│   ├── lesson04_error_service.dart
│   └── call_platform_service.dart   MethodChannel + EventChannel for Level 3
├── lessons/                      one screen per lesson
│   ├── lesson_01_platform_version.dart
│   ├── lesson_02_arguments.dart
│   ├── lesson_03_device_info.dart
│   ├── lesson_04_error_handling.dart
│   └── lesson13_…lesson17 (Level 3)
└── widgets/
    ├── lesson_scaffold.dart      shared frame + How it works / Mistakes / Try it
    └── output_card.dart          monospace result area

android/app/src/main/kotlin/com/example/platform_code_lab/
├── MainActivity.kt               channels for lessons 1-4, calls CallChannels.register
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
| 13-17 | `lab.platform_code_lab/call` (commands) + `lab.platform_code_lab/call_events` (state) |

## Roadmap

**Level 1 · Basics**

1. MethodChannel, no arguments — `getPlatformVersion()` returns a String.
2. MethodChannel with arguments — Map in, Map out, real type mapping.
3. Native device info — battery, model, OS version, app version.
4. Error handling — `result.error`, `notImplemented`, `PlatformException`, `MissingPluginException`.

**Level 2 · Intermediate** (next)

5. EventChannel — native -> Dart streams, `onListen` / `onCancel`.
6. Native -> Dart calls — `setMethodCallHandler` on the Dart side.
7. Native APIs with real use — share sheet, haptics, toast, dialer, clipboard.
8. Runtime permissions — granted / denied / permanently denied.
9. BasicMessageChannel — String, JSON and Standard codecs.
10. Threading — background coroutine / DispatchQueue, and what blocking the UI does.
11. Pigeon — a generated, type-safe API replacing a hand-written channel.
12. Platform views — `AndroidView` / `UiKitView`.

**Level 3 · Native call screen (Android only)**

13. Native call screen over the keyguard — `showWhenLocked`, `turnScreenOn`, launched from Dart.
14. Full-screen intent notification — `setFullScreenIntent`, Android 14 special access, heads-up fallback.
15. Foreground service — `phoneCall` type, ringtone, audio focus, 45 s timeout.
16. Cold start and the event bridge — prefs + buffered `EventChannel` while Dart is not running.
17. In-call screen and Flutter hand-off — one call, native owner, Flutter renderer.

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
