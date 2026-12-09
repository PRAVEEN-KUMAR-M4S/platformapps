import '../core/api_client.dart';

/// `/api/v1/notifications/devices` — where this phone wants its incoming-call
/// pushes to arrive.
///
/// Registration is best-effort on purpose: a call still works while both apps
/// are open (the callee's app polls the call list), so a phone without Google
/// Play Services or without notification permission must not be locked out of
/// the rest of the app.
class DeviceService {
  DeviceService(this._api);

  final ApiClient _api;

  Future<void> register({required String fcmToken, String platform = 'android'}) async {
    await _api.send(
      'POST',
      '/api/v1/notifications/devices',
      body: <String, Object?>{
        'token': fcmToken,
        'fcm_token': fcmToken,
        'platform': platform,
      },
    );
  }

  Future<void> markActive(String fcmToken) async {
    await _api.send(
      'PATCH',
      '/api/v1/notifications/devices/$fcmToken',
      body: const <String, Object?>{'active': true},
    );
  }

  /// Call this before clearing the tokens: the endpoint is authenticated.
  Future<void> remove(String fcmToken) async {
    await _api.send('DELETE', '/api/v1/notifications/devices/$fcmToken');
  }
}
