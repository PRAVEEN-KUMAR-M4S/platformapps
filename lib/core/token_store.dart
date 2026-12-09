import 'package:shared_preferences/shared_preferences.dart';

/// The token pair the backend returns from `/auth/signup`, `/auth/login` and
/// `/auth/refresh`.
///
/// The access token is short-lived and goes on every request; the refresh token
/// is long-lived and is only sent to `/auth/refresh`. Both are kept in
/// SharedPreferences rather than in memory so a cold start does not force a new
/// login.
class AuthTokens {
  const AuthTokens({required this.accessToken, required this.refreshToken});

  final String accessToken;
  final String refreshToken;

  /// A refresh response may omit the refresh token (rotation off). In that case
  /// the old one stays valid and must be kept.
  AuthTokens withRefresh([String fallback = '']) => AuthTokens(
        accessToken: accessToken,
        refreshToken: refreshToken.isEmpty ? fallback : refreshToken,
      );

  /// FastAPI code returns the pair flat, under `tokens`, or under `data`.
  /// Searching for the key instead of hard-coding one shape keeps the client
  /// working when the backend nests the response.
  static AuthTokens? fromApiResponse(Object? raw) {
    final Object? access = _find(raw, const <String>['access_token', 'accessToken']);
    if (access is! String || access.isEmpty) return null;
    final Object? refresh = _find(raw, const <String>['refresh_token', 'refreshToken']);
    return AuthTokens(
      accessToken: access,
      refreshToken: refresh is String ? refresh : '',
    );
  }
}

Object? _find(Object? node, List<String> keys) {
  if (node is Map) {
    for (final String key in keys) {
      final Object? value = node[key];
      if (value is String && value.isNotEmpty) return value;
    }
    for (final Object? value in node.values) {
      final Object? hit = _find(value, keys);
      if (hit != null) return hit;
    }
  } else if (node is List) {
    for (final Object? value in node) {
      final Object? hit = _find(value, keys);
      if (hit != null) return hit;
    }
  }
  return null;
}

class TokenStore {
  static const String _accessKey = 'auth.access_token';
  static const String _refreshKey = 'auth.refresh_token';

  Future<AuthTokens?> read() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? access = prefs.getString(_accessKey);
    if (access == null || access.isEmpty) return null;
    return AuthTokens(
      accessToken: access,
      refreshToken: prefs.getString(_refreshKey) ?? '',
    );
  }

  Future<void> write(AuthTokens tokens) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_accessKey, tokens.accessToken);
    await prefs.setString(_refreshKey, tokens.refreshToken);
  }

  Future<void> clear() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove(_accessKey);
    await prefs.remove(_refreshKey);
  }
}
