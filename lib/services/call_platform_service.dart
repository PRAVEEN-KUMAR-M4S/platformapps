import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/services.dart';

import '../models/call_models.dart';

/// Level 3 · the whole Dart side of the native call screen.
///
/// Two channels, for one reason: commands and state have different lifetimes.
/// - [channelName] is a MethodChannel: Dart asks, native answers, someone is
///   waiting for the reply.
/// - [eventChannelName] is an EventChannel: the call changes state whether or
///   not Dart exists (answered from the notification while the app was dead).
///
/// Everything here is Android-only. On iOS there is no equivalent for the
/// incoming-call screen (CallKit draws it, not you), so these calls are simply
/// unsupported and the lessons say so.
class CallPlatformService {
  CallPlatformService({MethodChannel? methodChannel, EventChannel? eventChannel})
      : _methodChannel = methodChannel ?? const MethodChannel(channelName),
        _eventChannel = eventChannel ?? const EventChannel(eventChannelName);

  /// Must match `CallChannels.METHOD_CHANNEL` in CallChannels.kt.
  static const String channelName = 'lab.platform_code_lab/call';

  /// Must match `CallChannels.EVENT_CHANNEL` in CallChannels.kt.
  static const String eventChannelName = 'lab.platform_code_lab/call_events';

  static bool get isSupported => Platform.isAndroid;

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;

  Stream<CallEvent>? _events;

  /// Broadcast on purpose: several lesson screens may listen, and the native
  /// side buffers events emitted before the first listener attaches.
  Stream<CallEvent> get events => _events ??= _eventChannel
      .receiveBroadcastStream()
      .map<CallEvent>(
        (Object? raw) => CallEvent.fromMap(Map<String, Object?>.from(raw! as Map)),
      )
      .asBroadcastStream();

  /// Lesson 13: open the native call screen with no service behind it.
  Future<bool> showCallScreen(CallRequest request) async =>
      await _methodChannel.invokeMethod<bool>('showCallScreen', request.toMap()) ?? false;

  /// Lessons 14+: notification + full-screen intent + foreground service.
  Future<bool> triggerIncomingCall(CallRequest request) async =>
      await _methodChannel.invokeMethod<bool>('triggerIncomingCall', request.toMap()) ?? false;

  Future<bool> answer(String callId) async =>
      await _methodChannel.invokeMethod<bool>('answer', callId) ?? false;

  Future<bool> decline(String callId) async =>
      await _methodChannel.invokeMethod<bool>('decline', callId) ?? false;

  Future<bool> end(String callId) async =>
      await _methodChannel.invokeMethod<bool>('end', callId) ?? false;

  Future<CallSnapshot?> currentCall() async => CallSnapshot.fromMap(await _statusMap('currentCall'));

  /// Lessons 16 and 17: the call that happened while the app was not running.
  Future<CallSnapshot?> consumePendingCall() async =>
      CallSnapshot.fromMap(await _statusMap('consumePendingCall'));

  Future<CallStatus> status() async => CallStatus.fromMap(await _statusMap('status'));

  /// Fire-and-forget: the permission answer arrives in
  /// `onRequestPermissionsResult`, not in this Future. Re-read [status] after.
  Future<void> requestNotificationPermission() async {
    await _methodChannel.invokeMethod<bool>('requestNotificationPermission');
  }

  /// Opens "Manage full screen intents" (Android 14+) or app notification
  /// settings below that, so the user can grant the FSI access by hand.
  Future<void> openFullScreenIntentSettings() async {
    await _methodChannel.invokeMethod<bool>('openFullScreenIntentSettings');
  }

  Future<Map<String, Object?>?> _statusMap(String method) async {
    final Object? raw = await _methodChannel.invokeMethod<Object>(method);
    if (raw is Map) {
      return Map<String, Object?>.from(raw);
    }
    return null;
  }
}
