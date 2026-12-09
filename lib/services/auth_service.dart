import '../core/api_client.dart';
import '../core/token_store.dart';
import '../models/app_user.dart';

/// `/api/v1/auth/*` as plain methods.
///
/// The token pair is returned to the caller instead of being stored here: the
/// session controller is the single place that decides when a session starts
/// and ends, so a login that fails halfway cannot leave half a session behind.
class AuthService {
  AuthService(this._api);

  final ApiClient _api;

  Future<AuthTokens> signup({
    required String email,
    required String password,
    String? fullName,
  }) async {
    final Object? raw = await _api.send(
      'POST',
      '/api/v1/auth/signup',
      authenticated: false,
      body: <String, Object?>{
        'email': email.trim(),
        'password': password,
        if (fullName != null && fullName.trim().isNotEmpty) 'full_name': fullName.trim(),
      },
    );
    return _requireTokens(raw, 'Sign up');
  }

  Future<AuthTokens> login({required String email, required String password}) async {
    final Object? raw = await _api.send(
      'POST',
      '/api/v1/auth/login',
      authenticated: false,
      body: <String, Object?>{'email': email.trim(), 'password': password},
    );
    return _requireTokens(raw, 'Log in');
  }

  /// Null means the backend answered but not with a user shape we understand;
  /// the caller decides whether that is fatal (the app keeps working).
  Future<AppUser?> me() async {
    final Object? raw = await _api.send('GET', '/api/v1/auth/me');
    return AppUser.fromApiResponse(raw);
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _api.send(
      'PUT',
      '/api/v1/auth/password',
      body: <String, Object?>{
        'current_password': currentPassword,
        'new_password': newPassword,
      },
    );
  }

  /// JWTs are stateless, so this is a courtesy call: if the backend keeps a
  /// revocation list it does its work, and if it does not, the local tokens are
  /// dropped anyway.
  Future<void> logout() async {
    try {
      await _api.send('POST', '/api/v1/auth/logout');
    } on ApiException {
      // Signing out locally must succeed even when the network does not.
    }
  }

  AuthTokens _requireTokens(Object? raw, String action) {
    final AuthTokens? tokens = AuthTokens.fromApiResponse(raw);
    if (tokens == null) {
      throw ApiException(
        200,
        '$action succeeded but the response had no access_token. '
        'Check the backend response shape.',
        detail: '$raw',
      );
    }
    return tokens;
  }
}
