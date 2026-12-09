/// A call as the FastAPI backend owns it.
///
/// This is deliberately separate from `models/call_models.dart`: that file
/// mirrors the Level 3 native call screen. This one mirrors the *server*
/// record, whose id is what the backend accepts/declines/ends and whose room
/// token is what ZEGO accepts.
///
/// The parsing is alias-tolerant because the server contract is snake_case and
/// a rename on one side should not silently break the client.
enum CallType {
  audio('audio'),
  video('video');

  const CallType(this.wireName);

  final String wireName;

  static CallType parse(Object? raw) =>
      raw == 'video' ? CallType.video : CallType.audio;
}

enum ServerCallStatus {
  ringing,
  accepted,
  declined,
  ended,
  missed,
  unknown;

  static ServerCallStatus parse(Object? raw) {
    final String text = raw?.toString().toLowerCase() ?? '';
    if (text.contains('accept') || text == 'active' || text.contains('ongoing')) {
      return ServerCallStatus.accepted;
    }
    if (text.contains('declin') || text.contains('reject')) return ServerCallStatus.declined;
    if (text.contains('miss')) return ServerCallStatus.missed;
    if (text.contains('end') || text.contains('complet') || text.contains('finish')) {
      return ServerCallStatus.ended;
    }
    if (text.contains('ring') || text.contains('pending') || text.contains('initiated')) {
      return ServerCallStatus.ringing;
    }
    return ServerCallStatus.unknown;
  }

  /// A finished call should not offer Accept/End again.
  bool get isTerminal =>
      this == ServerCallStatus.declined ||
      this == ServerCallStatus.ended ||
      this == ServerCallStatus.missed;

  String get label => switch (this) {
        ServerCallStatus.ringing => 'Ringing',
        ServerCallStatus.accepted => 'Accepted',
        ServerCallStatus.declined => 'Declined',
        ServerCallStatus.ended => 'Ended',
        ServerCallStatus.missed => 'Missed',
        ServerCallStatus.unknown => 'Unknown',
      };
}

class ServerCall {
  const ServerCall({
    required this.id,
    required this.callerId,
    required this.calleeId,
    required this.type,
    required this.status,
    this.roomId,
    this.token,
    this.callerName,
    this.calleeName,
    this.createdAt,
    this.durationSeconds,
  });

  final String id;
  final String callerId;
  final String calleeId;
  final CallType type;
  final ServerCallStatus status;

  /// The ZEGO room this call belongs to. The token is scoped to it, so joining
  /// a different room fails with an auth error rather than a join error.
  final String? roomId;

  /// Short-lived ZEGO room token minted by the backend.
  final String? token;

  final String? callerName;
  final String? calleeName;
  final DateTime? createdAt;
  final int? durationSeconds;

  bool get hasRoom => roomId != null && roomId!.isNotEmpty;
  bool get hasToken => token != null && token!.isNotEmpty;

  /// Both are required before the SDK can be started.
  bool get canJoin => hasRoom && hasToken;

  bool isCaller(String userId) => userId == callerId;

  String peerId(String myId) => myId == callerId ? calleeId : callerId;

  /// A name if the backend sent one, otherwise the id, which is all the user
  /// has to work with in a two-device test.
  String peerLabel(String myId) {
    final String? name = isCaller(myId) ? calleeName : callerName;
    if (name != null && name.trim().isNotEmpty) return name.trim();
    return peerId(myId);
  }

  static ServerCall? fromApiResponse(Object? raw) {
    Map<String, Object?>? json = _asMap(raw);
    if (json == null) return null;

    // Create/accept usually answer `{ "call": {...}, "token": "..." }`.
    final Map<String, Object?>? inner = _asMap(json['call'] ?? json['data']);
    if (inner != null) {
      json = <String, Object?>{
        ...inner,
        for (final String key in const <String>['token', 'zego_token', 'room_token'])
          if (json[key] != null) key: json[key],
      };
    }
    return fromJson(json);
  }

  static ServerCall? fromJson(Map<String, Object?> json) {
    final String? id = _string(json, const <String>['id', 'call_id', 'callId']);
    if (id == null) return null;

    final String caller = _string(json, const <String>['caller_id', 'callerId']) ?? '';
    final String callee = _string(json, const <String>['callee_id', 'calleeId']) ?? '';

    return ServerCall(
      id: id,
      callerId: caller,
      calleeId: callee,
      type: CallType.parse(_string(json, const <String>['call_type', 'callType', 'type'])),
      status: ServerCallStatus.parse(_string(json, const <String>['status', 'state'])),
      roomId: _string(json, const <String>['room_id', 'roomId', 'zego_room_id']),
      token: _string(json, const <String>['token', 'zego_token', 'room_token']),
      callerName: _string(json, const <String>['caller_name', 'callerName']),
      calleeName: _string(json, const <String>['callee_name', 'calleeName']),
      createdAt: DateTime.tryParse(
        _string(json, const <String>['created_at', 'createdAt', 'started_at']) ?? '',
      ),
      durationSeconds: _int(json, const <String>['duration_seconds', 'durationSeconds', 'duration']),
    );
  }
}

Map<String, Object?>? _asMap(Object? value) {
  if (value is Map) return Map<String, Object?>.from(value);
  return null;
}

String? _string(Map<String, Object?> json, List<String> keys) {
  for (final String key in keys) {
    final Object? value = json[key];
    if (value is String && value.isNotEmpty) return value;
  }
  return null;
}

int? _int(Map<String, Object?> json, List<String> keys) {
  for (final String key in keys) {
    final Object? value = json[key];
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) {
      final int? parsed = int.tryParse(value);
      if (parsed != null) return parsed;
    }
  }
  return null;
}
