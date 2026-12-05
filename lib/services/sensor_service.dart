import 'package:flutter/services.dart';

import '../models/sensor_models.dart';

/// Level 2 — every sensor channel in one place, mirroring `SensorChannels.kt`.
///
/// One channel for questions (availability, step totals, permissions) and one
/// EventChannel per sensor. A stream that never stops is the point: the native
/// side registers a sensor listener on `listen` and unregisters it on `cancel`,
/// so no polling timer is needed anywhere.
class SensorService {
  /// Must match `SensorChannels.METHOD_CHANNEL` character for character.
  static const String channelName = 'lab.platform_code_lab/sensors';

  static const String accelerometerChannelName =
      'lab.platform_code_lab/sensors/accelerometer';
  static const String gyroscopeChannelName =
      'lab.platform_code_lab/sensors/gyroscope';
  static const String magnetometerChannelName =
      'lab.platform_code_lab/sensors/magnetometer';
  static const String lightChannelName = 'lab.platform_code_lab/sensors/light';
  static const String proximityChannelName =
      'lab.platform_code_lab/sensors/proximity';
  static const String stepCounterChannelName =
      'lab.platform_code_lab/sensors/step';

  SensorService({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName);

  final MethodChannel _channel;

  /// Which of the six sensors this device actually has.
  ///
  /// Missing sensors are normal: emulators often have no step counter and no
  /// proximity sensor. This is data, not an error.
  Future<Map<String, bool>> availability() async {
    final Map<Object?, Object?>? raw = await _channel
        .invokeMapMethod<Object?, Object?>('availability');
    if (raw == null) return const <String, bool>{};
    return raw.map(
      (Object? key, Object? value) => MapEntry<String, bool>(
        key.toString(),
        value == true,
      ),
    );
  }

  /// Name, vendor, range, resolution and power draw of the available sensors.
  Future<List<SensorInfo>> sensorInfo() async {
    final List<Object?>? raw = await _channel.invokeMethod<List<Object?>>(
      'sensorInfo',
    );
    if (raw == null) return const <SensorInfo>[];
    return raw
        .whereType<Map<Object?, Object?>>()
        .map(SensorInfo.fromMap)
        .toList(growable: false);
  }

  /// Today's persisted step count (native SharedPreferences, survives restarts).
  Future<StepReading> dailySteps() async {
    final Map<Object?, Object?>? raw = await _channel
        .invokeMapMethod<Object?, Object?>('dailySteps');
    return StepReading.fromMap(raw ?? const <Object?, Object?>{});
  }

  Future<StepReading> resetDailySteps() async {
    final Map<Object?, Object?>? raw = await _channel
        .invokeMapMethod<Object?, Object?>('resetDailySteps');
    return StepReading.fromMap(raw ?? const <Object?, Object?>{});
  }

  /// ACTIVITY_RECOGNITION, required by TYPE_STEP_COUNTER on Android 10+.
  Future<bool> hasActivityPermission() async =>
      await _channel.invokeMethod<bool>('hasActivityPermission') ?? false;

  Future<bool> requestActivityPermission() async =>
      await _channel.invokeMethod<bool>('requestActivityPermission') ?? false;

  Stream<VectorReading> accelerometer() => _vector(accelerometerChannelName);

  Stream<VectorReading> gyroscope() => _vector(gyroscopeChannelName);

  Stream<VectorReading> magnetometer() => _vector(magnetometerChannelName);

  Stream<ScalarReading> light() => EventChannel(lightChannelName)
      .receiveBroadcastStream()
      .map(
        (Object? event) =>
            ScalarReading.fromMap(event as Map<Object?, Object?>),
      );

  Stream<ProximityReading> proximity() => EventChannel(proximityChannelName)
      .receiveBroadcastStream()
      .map(
        (Object? event) =>
            ProximityReading.fromMap(event as Map<Object?, Object?>),
      );

  Stream<StepReading> stepCounter() => EventChannel(stepCounterChannelName)
      .receiveBroadcastStream()
      .map(
        (Object? event) => StepReading.fromMap(event as Map<Object?, Object?>),
      );

  Stream<VectorReading> _vector(String channelName) => EventChannel(
    channelName,
  ).receiveBroadcastStream().map(
    (Object? event) => VectorReading.fromMap(event as Map<Object?, Object?>),
  );
}
