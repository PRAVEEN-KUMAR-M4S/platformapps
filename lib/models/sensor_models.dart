import 'dart:math' as math;

/// Sensor accuracy as Android reports it (SensorManager.SENSOR_STATUS_*).
///
/// A magnetometer usually starts at `unreliable` after boot and climbs once the
/// device has moved; that is why a compass asks you to wave it in a figure 8.
enum SensorAccuracy { unknown, unreliable, low, medium, high }

SensorAccuracy sensorAccuracyFromNative(Object? code) {
  switch (code) {
    case 0:
      return SensorAccuracy.unreliable;
    case 1:
      return SensorAccuracy.low;
    case 2:
      return SensorAccuracy.medium;
    case 3:
      return SensorAccuracy.high;
    default:
      return SensorAccuracy.unknown;
  }
}

String sensorAccuracyLabel(SensorAccuracy accuracy) {
  switch (accuracy) {
    case SensorAccuracy.unreliable:
      return 'unreliable';
    case SensorAccuracy.low:
      return 'low';
    case SensorAccuracy.medium:
      return 'medium';
    case SensorAccuracy.high:
      return 'high';
    case SensorAccuracy.unknown:
      return 'unknown';
  }
}

double _asDouble(Object? value) => (value as num?)?.toDouble() ?? 0;

int _asInt(Object? value) => (value as num?)?.toInt() ?? 0;

/// Accelerometer (m/s²) or gyroscope (rad/s): three axes.
class VectorReading {
  const VectorReading({
    required this.x,
    required this.y,
    required this.z,
    required this.accuracy,
    required this.timestampNanos,
  });

  final double x;
  final double y;
  final double z;
  final SensorAccuracy accuracy;

  /// Hardware timestamp, nanoseconds since boot (not wall-clock time).
  final int timestampNanos;

  /// Length of the vector. For the accelerometer this is ~9.81 at rest, because
  /// gravity is part of the measurement.
  double get magnitude => math.sqrt(x * x + y * y + z * z);

  factory VectorReading.fromMap(Map<Object?, Object?> map) => VectorReading(
    x: _asDouble(map['x']),
    y: _asDouble(map['y']),
    z: _asDouble(map['z']),
    accuracy: sensorAccuracyFromNative(map['accuracy']),
    timestampNanos: _asInt(map['timestampNanos']),
  );
}

/// Ambient light in lux, or any other single-value sensor.
class ScalarReading {
  const ScalarReading({
    required this.value,
    required this.accuracy,
    required this.timestampNanos,
  });

  final double value;
  final SensorAccuracy accuracy;
  final int timestampNanos;

  factory ScalarReading.fromMap(Map<Object?, Object?> map) => ScalarReading(
    value: _asDouble(map['value']),
    accuracy: sensorAccuracyFromNative(map['accuracy']),
    timestampNanos: _asInt(map['timestampNanos']),
  );
}

/// Proximity sensors report "near" or "far", not a distance in centimetres.
class ProximityReading {
  const ProximityReading({
    required this.value,
    required this.maxRange,
    required this.isNear,
    required this.timestampNanos,
  });

  final double value;
  final double maxRange;
  final bool isNear;
  final int timestampNanos;

  factory ProximityReading.fromMap(Map<Object?, Object?> map) => ProximityReading(
    value: _asDouble(map['value']),
    maxRange: _asDouble(map['maxRange']),
    isNear: map['isNear'] == true,
    timestampNanos: _asInt(map['timestampNanos']),
  );
}

/// The step counter, as the native side keeps it: today's total plus the raw
/// "steps since boot" number.
class StepReading {
  const StepReading({
    required this.daily,
    required this.raw,
    required this.date,
  });

  final int daily;

  /// Raw hardware counter since boot, or -1 when it has not been read yet.
  final int raw;
  final String date;

  factory StepReading.fromMap(Map<Object?, Object?> map) => StepReading(
    daily: _asInt(map['daily']),
    raw: _asInt(map['raw']),
    date: (map['date'] as String?) ?? '—',
  );
}

/// Static information about one sensor, from `SensorManager.getDefaultSensor`.
class SensorInfo {
  const SensorInfo({
    required this.key,
    required this.name,
    required this.vendor,
    required this.type,
    required this.maxRange,
    required this.resolution,
    required this.power,
    required this.minDelayUs,
    required this.isWakeUp,
  });

  final String key;
  final String name;
  final String vendor;
  final int type;
  final double maxRange;
  final double resolution;

  /// Milliamps the sensor draws while active. Useful when deciding a sample rate.
  final double power;
  final int minDelayUs;
  final bool isWakeUp;

  factory SensorInfo.fromMap(Map<Object?, Object?> map) => SensorInfo(
    key: (map['key'] as String?) ?? 'unknown',
    name: (map['name'] as String?) ?? '—',
    vendor: (map['vendor'] as String?) ?? '—',
    type: _asInt(map['type']),
    maxRange: _asDouble(map['maxRange']),
    resolution: _asDouble(map['resolution']),
    power: _asDouble(map['power']),
    minDelayUs: _asInt(map['minDelayUs']),
    isWakeUp: map['isWakeUp'] == true,
  );
}
