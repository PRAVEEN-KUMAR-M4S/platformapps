/// Dart mirror of the native `CallState` enum.
///
/// The values are reconstructed from the string the native side sends, so a
/// typo in Kotlin shows up as a fallback to `ringing` instead of a crash. That
/// fallback is deliberate: a wrong label beats a dead call screen.
enum CallState {
  ringing,
  answering,
  active,
  ended,
  missed,
  declined;

  static CallState fromNative(String? raw) => CallState.values.firstWhere(
        (CallState value) => value.name == raw,
        orElse: () => CallState.ringing,
      );

  bool get isTerminal =>
      this == CallState.ended || this == CallState.missed || this == CallState.declined;

  bool get isRinging => this == CallState.ringing || this == CallState.answering;
}

/// What Dart sends when it asks for a call to start.
///
/// `callId` is optional: leaving it null lets the native side mint one, which is
/// what a real backend payload would normally supply.
class CallRequest {
  const CallRequest({
    this.callId,
    required this.callerName,
    required this.callerHandle,
  });

  final String? callId;
  final String callerName;
  final String callerHandle;

  Map<String, Object?> toMap() => <String, Object?>{
        'callId': callId,
        'callerName': callerName,
        'callerHandle': callerHandle,
      };
}

/// A call as it currently exists on the native side.
class CallSnapshot {
  const CallSnapshot({
    required this.callId,
    required this.callerName,
    required this.callerHandle,
    required this.state,
    required this.startedAt,
    required this.secondsRemaining,
  });

  final String callId;
  final String callerName;
  final String callerHandle;
  final CallState state;
  final int startedAt;
  final int secondsRemaining;

  /// Returns null for the empty reply the native side sends when there is no
  /// call, which is the common case and not an error.
  static CallSnapshot? fromMap(Map<String, Object?>? map) {
    if (map == null) return null;
    final Object? id = map['callId'];
    if (id is! String || id.isEmpty) return null;
    return CallSnapshot(
      callId: id,
      callerName: map['callerName'] as String? ?? 'Unknown caller',
      callerHandle: map['callerHandle'] as String? ?? '',
      state: CallState.fromNative(map['state'] as String?),
      startedAt: _asInt(map['startedAt']),
      secondsRemaining: _asInt(map['secondsRemaining']),
    );
  }

  Duration get elapsed => Duration(
        milliseconds: DateTime.now().millisecondsSinceEpoch - startedAt,
      );

  /// Two digits, so the log reads like a call log instead of a debug dump.
  String get elapsedLabel {
    final int seconds = elapsed.inSeconds.clamp(0, 359999);
    final String minutes = (seconds ~/ 60).toString().padLeft(2, '0');
    final String rest = (seconds % 60).toString().padLeft(2, '0');
    return '$minutes:$rest';
  }
}

/// One state change pushed from the EventChannel.
class CallEvent {
  const CallEvent({
    required this.callId,
    required this.callerName,
    required this.state,
    required this.startedAt,
    this.reason,
  });

  final String callId;
  final String callerName;
  final CallState state;
  final int startedAt;

  /// Why the call reached this state: `incoming`, `answered`, `declined`,
  /// `ended`, `timeout`. Null for the initial snapshot.
  final String? reason;

  factory CallEvent.fromMap(Map<String, Object?> map) => CallEvent(
        callId: map['callId'] as String? ?? '',
        callerName: map['callerName'] as String? ?? '',
        state: CallState.fromNative(map['state'] as String?),
        startedAt: _asInt(map['startedAt']),
        reason: map['reason'] as String?,
      );

  String get label {
    final String suffix = reason == null ? '' : ' ($reason)';
    return '${state.name}$suffix · $callerName';
  }
}

/// The two Android permissions the call screen depends on, as one value.
class CallStatus {
  const CallStatus({
    required this.canUseFullScreenIntent,
    required this.notificationsEnabled,
  });

  final bool canUseFullScreenIntent;
  final bool notificationsEnabled;

  bool get isReady => canUseFullScreenIntent && notificationsEnabled;

  static CallStatus fromMap(Map<String, Object?>? map) => CallStatus(
        canUseFullScreenIntent: map?['canUseFullScreenIntent'] as bool? ?? false,
        notificationsEnabled: map?['notificationsEnabled'] as bool? ?? false,
      );
}

int _asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return 0;
}
