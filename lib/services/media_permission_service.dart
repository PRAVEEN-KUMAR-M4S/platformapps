import 'package:flutter/services.dart';

/// The two runtime permissions ZEGO cannot work without.
///
/// Requested through the app's own MethodChannel rather than a permission
/// plugin: it is five lines of Kotlin, avoids a dependency that would raise
/// `compileSdk`, and keeps the permission answer in the same
/// `onRequestPermissionsResult` the sensor lessons already use.
class MediaPermissionService {
  static const MethodChannel _channel = MethodChannel('lab.platform_code_lab/media');

  /// Returns false only when the user (or the platform) refused. On iOS and
  /// desktop this reports true and lets the SDK ask; this app builds calls on
  /// Android.
  static Future<bool> request() async {
    try {
      final Map<Object?, Object?>? result =
          await _channel.invokeMethod<Map<Object?, Object?>>('requestMediaPermissions');
      if (result == null) return true;
      return result['camera'] == true && result['microphone'] == true;
    } on MissingPluginException {
      return true;
    } on PlatformException {
      return false;
    }
  }
}
