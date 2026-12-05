import 'package:flutter/services.dart';

/// Immutable snapshot of what the native side reported.
class DeviceInfo {
  const DeviceInfo({
    required this.batteryLevel,
    required this.deviceModel,
    required this.osVersion,
    required this.apiLevel,
    required this.appVersion,
    required this.isPhysicalDevice,
    required this.locale,
    required this.screenWidthDp,
  });

  /// 0-100, or null when the platform cannot report it (emulator, iOS simulator).
  final int? batteryLevel;
  final String deviceModel;
  final String osVersion;
  final bool isPhysicalDevice;
  final String locale;
  final int screenWidthDp;

  /// Android API level only. iOS sends NSNull for this key, which arrives as null.
  final int? apiLevel;
  final String appVersion;
}

/// Lesson 3 — read real platform APIs and return one Map.
class DeviceInfoService {
  /// Must match `CHANNEL_03` in MainActivity.kt / `channel03` in AppDelegate.swift.
  static const String channelName = 'lab.platform_code_lab/lesson_03';

  DeviceInfoService({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName);

  final MethodChannel _channel;

  Future<DeviceInfo> getDeviceInfo() async {
    final Map<String, dynamic>? map = await _channel
        .invokeMapMethod<String, dynamic>('getDeviceInfo');

    if (map == null) {
      throw PlatformException(
        code: 'NULL_REPLY',
        message: 'Native returned null instead of a Map.',
      );
    }

    return DeviceInfo(
      batteryLevel: _asInt(map['batteryLevel']),
      deviceModel: map['deviceModel']?.toString() ?? 'unknown',
      osVersion: map['osVersion']?.toString() ?? 'unknown',
      apiLevel: _asInt(map['apiLevel']),
      appVersion: map['appVersion']?.toString() ?? 'unknown',
      isPhysicalDevice: map['isPhysicalDevice'],
      locale: map['locale'],
      screenWidthDp: map['screenWidthDp'],
    );
  }

  /// Numbers crossing the codec arrive as `int` or `double` depending on the
  /// platform call, so never assume `as int`.
  int? _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return null;
  }
}
