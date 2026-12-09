import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../core/api_client.dart';
import '../models/server_call.dart';

/// `/api/v1/calls` — the server side of a call.
///
/// The flow is: create (caller gets a room token) -> push reaches the callee ->
/// accept (callee gets its own room token) -> both join the ZEGO room -> either
/// side ends the call.
class CallsService {
  CallsService(this._api);

  final ApiClient _api;

  Future<ServerCall> create({
    required String calleeId,
    required CallType type,
  }) async {
    final Object? raw = await _send(
      'POST',
      '/api/v1/calls',
      body: <String, Object?>{
        // The backend's schema names this field; `callee_user_id` is sent as
        // well because Pydantic ignores unknown keys and a rename on the
        // server then costs nothing on the client.
        'callee_id': calleeId.trim(),
        'callee_user_id': calleeId.trim(),
        'call_type': type.wireName,
      },
    );
    return _requireCall(raw, 'Create call');
  }

  /// The callee's second half of the handshake: this is what returns *their*
  /// room token, scoped to the same room as the caller's.
  Future<ServerCall> accept(String callId) async {
    final Object? raw = await _send('POST', '/api/v1/calls/$callId/accept');
    return _requireCall(raw, 'Accept call');
  }

  Future<ServerCall> decline(String callId) async {
    final Object? raw = await _send('POST', '/api/v1/calls/$callId/decline');
    // Decline may answer 204 with no body; the local status is then the truth.
    return ServerCall.fromApiResponse(raw) ??
        ServerCall(
          id: callId,
          callerId: '',
          calleeId: '',
          type: CallType.audio,
          status: ServerCallStatus.declined,
        );
  }

  Future<ServerCall> end(String callId) async {
    final Object? raw = await _send('POST', '/api/v1/calls/$callId/end');
    return ServerCall.fromApiResponse(raw) ??
        ServerCall(
          id: callId,
          callerId: '',
          calleeId: '',
          type: CallType.audio,
          status: ServerCallStatus.ended,
        );
  }

  Future<ServerCall?> get(String callId) async {
    final Object? raw = await _send('GET', '/api/v1/calls/$callId');
    return ServerCall.fromApiResponse(raw);
  }

  /// Newest first, as the server returns them.
  Future<List<ServerCall>> history({int limit = 50}) async {
    final Object? raw = await _send(
      'GET',
      '/api/v1/calls',
      query: <String, String>{'limit': '$limit'},
    );

    Object? list = raw;
    if (raw is Map) {
      list =
          raw['calls'] ?? raw['items'] ?? raw['results'] ?? raw['data'] ?? raw;
    }
    if (list is! List) return const <ServerCall>[];

    return list
        .cast<Object?>()
        .map(ServerCall.fromApiResponse)
        .whereType<ServerCall>()
        .toList();
  }

  Future<Object?> _send(
    String method,
    String path, {
    Map<String, Object?>? body,
    Map<String, String>? query,
  }) async {
    final String api =
        '$method $path'
        '${query == null || query.isEmpty ? '' : '?${Uri(queryParameters: query).query}'}';
    try {
      final Object? response = await _api.send(
        method,
        path,
        body: body,
        query: query,
      );
      _logApi(api: api, body: body, response: response);
      return response;
    } on ApiException catch (error) {
      _logApi(
        api: api,
        body: body,
        response: _decodeErrorResponse(error.detail),
        statusCode: error.statusCode,
      );
      rethrow;
    }
  }

  void _logApi({
    required String api,
    required Map<String, Object?>? body,
    required Object? response,
    int? statusCode,
  }) {
    if (!kDebugMode) return;
    debugPrint(
      'CALLS_API ${jsonEncode(<String, Object?>{'api': api, 'body': _redact(body), 'response': _redact(response), 'statusCode': ?statusCode})}',
    );
  }

  Object? _decodeErrorResponse(String? detail) {
    if (detail == null) return null;
    try {
      return jsonDecode(detail);
    } on FormatException {
      return '[non-JSON response omitted]';
    }
  }

  Object? _redact(Object? value) {
    if (value is Map) {
      return <String, Object?>{
        for (final MapEntry<Object?, Object?> entry in value.entries)
          entry.key.toString(): _isSensitive(entry.key.toString())
              ? '[REDACTED]'
              : _redact(entry.value),
      };
    }
    if (value is List) return value.map(_redact).toList();
    return value;
  }

  bool _isSensitive(String key) {
    final String normalized = key.toLowerCase();
    return normalized.contains('token') ||
        normalized.contains('secret') ||
        normalized.contains('password') ||
        normalized.contains('authorization');
  }

  ServerCall _requireCall(Object? raw, String action) {
    final ServerCall? call = ServerCall.fromApiResponse(raw);
    if (call == null) {
      throw ApiException(
        200,
        '$action succeeded but the response had no call id. '
        'Check the backend response shape.',
        detail: '$raw',
      );
    }
    return call;
  }
}
