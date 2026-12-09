import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'token_store.dart';

/// One failure shape for transport errors, HTTP errors and FastAPI validation
/// errors, so a screen only has to catch [ApiException] and print `message`.
class ApiException implements Exception {
  ApiException(this.statusCode, this.message, {this.detail});

  /// 0 means the request never reached the server.
  final int statusCode;
  final String message;

  /// Raw response body, kept for debugging without leaking it into the UI.
  final String? detail;

  bool get isNetwork => statusCode == 0;
  bool get isUnauthorized => statusCode == 401;

  @override
  String toString() => message;
}

/// Thin JSON client for the FastAPI backend.
///
/// Two responsibilities only:
/// 1. attach the bearer token, and
/// 2. on a single 401, refresh once and retry — the common case when the app
///    was in the background past the access-token lifetime.
class ApiClient {
  ApiClient({required String baseUrl, required this.tokenStore, http.Client? httpClient})
      : baseUrl = baseUrl.replaceAll(RegExp(r'/+$'), ''),
        _http = httpClient ?? http.Client();

  final String baseUrl;
  final TokenStore tokenStore;
  final http.Client _http;

  /// Called when a refresh fails: the session is gone and the app must return
  /// to the sign-in screen.
  void Function()? onSessionExpired;

  Future<bool>? _refreshing;

  Future<Object?> send(
    String method,
    String path, {
    Map<String, Object?>? body,
    bool authenticated = true,
    Map<String, String>? query,
  }) async {
    try {
      return await _sendOnce(
        method,
        path,
        body: body,
        authenticated: authenticated,
        query: query,
      );
    } on ApiException catch (error) {
      if (!error.isUnauthorized || !authenticated) rethrow;
      final bool refreshed = await _refreshTokens();
      if (!refreshed) {
        onSessionExpired?.call();
        rethrow;
      }
      return _sendOnce(method, path, body: body, authenticated: true, query: query);
    }
  }

  Future<Object?> _sendOnce(
    String method,
    String path, {
    Map<String, Object?>? body,
    required bool authenticated,
    Map<String, String>? query,
  }) async {
    Uri uri = Uri.parse('$baseUrl$path');
    if (query != null && query.isNotEmpty) {
      uri = uri.replace(queryParameters: query);
    }

    final http.Request request = http.Request(method, uri);
    request.headers['Accept'] = 'application/json';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    if (authenticated) {
      final AuthTokens? tokens = await tokenStore.read();
      if (tokens != null) {
        request.headers['Authorization'] = 'Bearer ${tokens.accessToken}';
      }
    }

    // Printed only in debug builds: the fastest way to tell "the request was
    // never made" from "the request failed" is to read the run console.
    if (kDebugMode) debugPrint('-> $method $uri');

    late http.Response response;
    try {
      final http.StreamedResponse streamed =
          await _http.send(request).timeout(const Duration(seconds: 20));
      response = await http.Response.fromStream(streamed).timeout(const Duration(seconds: 20));
    } on TimeoutException {
      if (kDebugMode) debugPrint('<- TIMEOUT $method $uri');
      throw ApiException(0, _unreachable('it did not answer within 20 s'));
    } on http.ClientException catch (error) {
      if (kDebugMode) debugPrint('<- FAILED $method $uri: ${error.message}');
      throw ApiException(0, _unreachable(error.message));
    }

    if (kDebugMode) debugPrint('<- ${response.statusCode} $method $uri');

    final Object? decoded = _decode(response.body);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return decoded;
    }
    throw ApiException(
      response.statusCode,
      _messageFor(decoded, response.statusCode),
      detail: response.body.isEmpty ? null : response.body,
    );
  }

  /// A transport failure almost always means the phone cannot see the PC's
  /// server, so the message names the two fixes rather than just the URL.
  String _unreachable(String reason) =>
      'Cannot reach the API at $baseUrl ($reason).\n'
      'Is the backend running and reachable from this device? On a USB phone: '
      'adb reverse tcp:8000 tcp:8000, then use http://127.0.0.1:8000.';

  Future<bool> _refreshTokens() {
    final Future<bool>? inFlight = _refreshing;
    if (inFlight != null) return inFlight;
    final Future<bool> future = _doRefresh();
    _refreshing = future;
    return future.whenComplete(() => _refreshing = null);
  }

  Future<bool> _doRefresh() async {
    final AuthTokens? stored = await tokenStore.read();
    if (stored == null || stored.refreshToken.isEmpty) return false;
    try {
      final Object? raw = await _sendOnce(
        'POST',
        '/api/v1/auth/refresh',
        body: <String, Object?>{'refresh_token': stored.refreshToken},
        authenticated: false,
      );
      final AuthTokens? refreshed = AuthTokens.fromApiResponse(raw);
      if (refreshed == null) return false;
      await tokenStore.write(refreshed.withRefresh(stored.refreshToken));
      return true;
    } on ApiException {
      return false;
    }
  }

  static Object? _decode(String body) {
    final String trimmed = body.trim();
    if (trimmed.isEmpty) return null;
    try {
      return jsonDecode(trimmed);
    } on FormatException {
      return trimmed;
    }
  }

  static String _messageFor(Object? decoded, int statusCode) {
    if (decoded is Map) {
      final Object? detail = decoded['detail'] ?? decoded['message'] ?? decoded['error'];
      if (detail is String && detail.isNotEmpty) return detail;
      if (detail is List) {
        final List<String> parts = <String>[];
        for (final Object? item in detail) {
          if (item is Map) {
            final Object? msg = item['msg'] ?? item['message'];
            final Object? loc = item['loc'];
            final String where = loc is List ? loc.skip(1).join('.') : '';
            if (msg is String && msg.isNotEmpty) {
              parts.add(where.isEmpty ? msg : '$where: $msg');
            }
          }
        }
        if (parts.isNotEmpty) return parts.join('\n');
      }
    }
    return 'Request failed (HTTP $statusCode).';
  }
}
