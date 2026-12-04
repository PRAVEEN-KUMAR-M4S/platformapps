import 'package:flutter/services.dart';

/// Lesson 4 — every way a native call can fail, behind one small API.
///
/// None of these methods catch anything: the exceptions are the lesson, and the
/// screen displays them. In production code you would usually convert them into
/// a typed result (sealed class / Result type) at this service boundary.
class ErrorDemoService {
  /// Must match `CHANNEL_04` in MainActivity.kt / `channel04` in AppDelegate.swift.
  static const String channelName = 'lab.platform_code_lab/lesson_04';

  /// Deliberately has NO native handler anywhere: this is how you reproduce
  /// MissingPluginException without deleting code.
  static const String missingChannelName = 'lab.platform_code_lab/lesson_04_not_registered';

  ErrorDemoService({MethodChannel? channel, MethodChannel? missingChannel})
      : _channel = channel ?? const MethodChannel(channelName),
        _missingChannel = missingChannel ?? const MethodChannel(missingChannelName);

  final MethodChannel _channel;
  final MethodChannel _missingChannel;

  Future<String> succeed() async {
    final String? value = await _channel.invokeMethod<String>('alwaysSucceeds');
    return value ?? '<null>';
  }

  /// Native throws `PlatformException(code: 'DIVIDE_BY_ZERO', details: {a, b})`.
  Future<double> divide({required double a, required double b}) async {
    // `num` because Kotlin `a / b` is a Double; keeping num also tolerates a
    // native implementation that returns an int.
    final num? value = await _channel.invokeMethod<num>(
      'divide',
      <String, dynamic>{'a': a, 'b': b},
    );
    if (value == null) {
      throw PlatformException(code: 'NULL_REPLY', message: 'Native returned null.');
    }
    return value.toDouble();
  }

  /// Native answers with `result.notImplemented()`. Both Android and iOS turn
  /// that into a MissingPluginException on the Dart side, not a PlatformException.
  Future<String> callNotImplemented() async {
    final String? value = await _channel.invokeMethod<String>('legacyExperimental');
    return value ?? '<null>';
  }

  /// No native handler exists for this channel at all.
  Future<String> callMissingPlugin() async {
    final String? value = await _missingChannel.invokeMethod<String>('anything');
    return value ?? '<null>';
  }

  /// Native keeps the result object, answers after 1.5 s, still on the UI thread.
  Future<String> slowSuccess() async {
    final String? value = await _channel.invokeMethod<String>('slowSuccess');
    return value ?? '<null>';
  }
}
