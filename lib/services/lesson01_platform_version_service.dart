import 'package:flutter/services.dart';

/// Lesson 1 — the smallest possible MethodChannel: no arguments, one String back.
///
/// One service class per channel keeps the channel name in exactly one place on
/// the Dart side. There is no compile-time link to Kotlin/Swift, so the name is
/// also shown in the UI: a typo then shows up as MissingPluginException.
class PlatformVersionService {
  /// Must match `CHANNEL_01` in MainActivity.kt and `channel01` in AppDelegate.swift,
  /// character for character. Convention: `<reverse-domain>/<feature>`.
  static const String channelName = 'lab.platform_code_lab/lesson_01';

  /// Injecting the channel lets a widget test swap in
  /// `TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
  /// .setMockMethodCallHandler(...)` instead of needing a device.
  PlatformVersionService({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName);

  final MethodChannel _channel;

  /// Returns e.g. `Android 15 (API 35)` or `iOS 18.2`.
  ///
  /// The `<String>` is a *cast*, not a hint: if native sends an int this throws
  /// instead of converting, which is exactly the signal you want while learning.
  Future<String> getPlatformVersion() async {
    final String? version = await _channel.invokeMethod<String>(
      'getPlatformVersion',
    );
    return version ?? 'native returned null';
  }

  Future<String> getPlatformBuildId() async {
    final String? buildId = await _channel.invokeMethod<String>(
      'getPlatformBuildID',
    );
    return buildId ?? 'native returned null';
  }
}
