import 'models/lesson.dart';
import 'lessons/lesson_01_platform_version.dart';
import 'lessons/lesson_02_arguments.dart';
import 'lessons/lesson_03_device_info.dart';
import 'lessons/lesson_04_error_handling.dart';
import 'lessons/lesson_05_sensor_monitor.dart';
import 'lessons/lesson_06_spirit_level.dart';
import 'lessons/lesson_07_shake.dart';
import 'lessons/lesson_08_compass.dart';
import 'lessons/lesson_09_steps.dart';
import 'lessons/lesson_10_proximity.dart';
import 'lessons/lesson_11_light_meter.dart';
import 'lessons/lesson13_native_call_ui.dart';
import 'lessons/lesson14_full_screen_intent.dart';
import 'lessons/lesson15_foreground_service.dart';
import 'lessons/lesson16_cold_start_bridge.dart';
import 'lessons/lesson17_in_call_screen.dart';

/// Single source of truth for the roadmap shown on the home screen.
///
/// Lesson 12 is listed but has no [builder] yet, so the home screen renders it as
/// "next" instead of pretending it works.
final List<Lesson> lessonCatalog = <Lesson>[
  Lesson(
    number: 1,
    level: 1,
    title: 'MethodChannel, no arguments',
    subtitle: 'invokeMethod -> String, one round trip',
    builder: (_) => const Lesson01PlatformVersion(),
  ),
  Lesson(
    number: 2,
    level: 1,
    title: 'MethodChannel with arguments',
    subtitle: 'Map in, Map out, Dart <-> Kotlin/Swift number types',
    builder: (_) => const Lesson02Arguments(),
  ),
  Lesson(
    number: 3,
    level: 1,
    title: 'Native device info',
    subtitle: 'battery, model, OS version, app version',
    builder: (_) => const Lesson03DeviceInfo(),
  ),
  Lesson(
    number: 4,
    level: 1,
    title: 'Error handling',
    subtitle: 'result.error / notImplemented / MissingPluginException',
    builder: (_) => const Lesson04ErrorHandling(),
  ),
  // Level 2 is one architecture learned seven times: a MethodChannel for the
  // questions, an EventChannel per sensor for the data, and all interpretation
  // (angles, headings, thresholds) done in Dart.
  Lesson(
    number: 5,
    level: 2,
    title: 'Live sensor monitor',
    subtitle: 'EventChannel: accelerometer + gyroscope, availability, start/stop',
    builder: (_) => const Lesson05SensorMonitor(),
  ),
  Lesson(
    number: 6,
    level: 2,
    title: 'Digital spirit level',
    subtitle: 'gravity -> roll/pitch angles, moving bubble, level tolerance',
    builder: (_) => const Lesson06SpiritLevel(),
  ),
  Lesson(
    number: 7,
    level: 2,
    title: 'Shake detection',
    subtitle: '|a| magnitude, threshold, hysteresis, shake counter',
    builder: (_) => const Lesson07Shake(),
  ),
  Lesson(
    number: 8,
    level: 2,
    title: 'Digital compass',
    subtitle: 'magnetometer + accelerometer, tilt compensation, rotating needle',
    builder: (_) => const Lesson08Compass(),
  ),
  Lesson(
    number: 9,
    level: 2,
    title: 'Step counter',
    subtitle: 'TYPE_STEP_COUNTER, ACTIVITY_RECOGNITION, daily count in prefs',
    builder: (_) => const Lesson09Steps(),
  ),
  Lesson(
    number: 10,
    level: 2,
    title: 'Proximity sensor',
    subtitle: 'on-change events, near/far, simulated screen off',
    builder: (_) => const Lesson10Proximity(),
  ),
  Lesson(
    number: 11,
    level: 2,
    title: 'Ambient light meter',
    subtitle: 'lux, log gauge, thresholds, theme follows the light',
    builder: (_) => const Lesson11LightMeter(),
  ),
  Lesson(
    number: 12,
    level: 2,
    title: 'Platform views',
    subtitle: 'AndroidView / UiKitView with a native TextView / UILabel',
  ),
  // Level 3 is Android-only: it is the one place where "the platform code is the
  // product". A custom incoming-call screen cannot be a Flutter widget and has
  // no iOS equivalent (CallKit draws that screen for you), so there is no Swift
  // counterpart to these five lessons.
  Lesson(
    number: 13,
    level: 3,
    title: 'Native call screen over the keyguard',
    subtitle: 'showWhenLocked + turnScreenOn, launched from Dart',
    builder: (_) => const Lesson13NativeCallUi(),
  ),
  Lesson(
    number: 14,
    level: 3,
    title: 'Full-screen intent notification',
    subtitle: 'setFullScreenIntent, Android 14 special access, heads-up fallback',
    builder: (_) => const Lesson14FullScreenIntent(),
  ),
  Lesson(
    number: 15,
    level: 3,
    title: 'Foreground service for the call',
    subtitle: 'phoneCall type, ringtone, audio focus, 45 s timeout',
    builder: (_) => const Lesson15ForegroundService(),
  ),
  Lesson(
    number: 16,
    level: 3,
    title: 'Cold start and the event bridge',
    subtitle: 'prefs + buffered EventChannel while Dart is not running',
    builder: (_) => const Lesson16ColdStartBridge(),
  ),
  Lesson(
    number: 17,
    level: 3,
    title: 'In-call screen and Flutter hand-off',
    subtitle: 'one call, native owner, Flutter renderer',
    builder: (_) => const Lesson17InCallScreen(),
  ),
];
