import 'models/lesson.dart';
import 'lessons/lesson_01_platform_version.dart';
import 'lessons/lesson_02_arguments.dart';
import 'lessons/lesson_03_device_info.dart';
import 'lessons/lesson_04_error_handling.dart';
import 'lessons/lesson13_native_call_ui.dart';
import 'lessons/lesson14_full_screen_intent.dart';
import 'lessons/lesson15_foreground_service.dart';
import 'lessons/lesson16_cold_start_bridge.dart';
import 'lessons/lesson17_in_call_screen.dart';

/// Single source of truth for the roadmap shown on the home screen.
///
/// Lessons 5-12 are listed now but have no [builder] yet, so the home screen
/// renders them as "next" instead of pretending they work.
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
  Lesson(
    number: 5,
    level: 2,
    title: 'EventChannel',
    subtitle: 'native -> Dart stream with onListen / onCancel',
  ),
  Lesson(
    number: 6,
    level: 2,
    title: 'Native -> Dart calls',
    subtitle: 'setMethodCallHandler on the Dart side',
  ),
  Lesson(
    number: 7,
    level: 2,
    title: 'Native APIs with real use',
    subtitle: 'share sheet, haptics, toast, dialer, clipboard',
  ),
  Lesson(
    number: 8,
    level: 2,
    title: 'Runtime permissions',
    subtitle: 'granted / denied / permanently denied',
  ),
  Lesson(
    number: 9,
    level: 2,
    title: 'BasicMessageChannel',
    subtitle: 'String, JSON and Standard codecs',
  ),
  Lesson(
    number: 10,
    level: 2,
    title: 'Threading',
    subtitle: 'background coroutine / DispatchQueue, no UI jank',
  ),
  Lesson(
    number: 11,
    level: 2,
    title: 'Type-safe channels with Pigeon',
    subtitle: 'generated API instead of hand-written strings',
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
