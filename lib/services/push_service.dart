import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../firebase_options.dart';
import '../models/server_call.dart';

/// One incoming-call push, reduced to the fields the UI needs.
class IncomingCallPush {
  const IncomingCallPush({
    required this.callId,
    required this.callerName,
    required this.type,
    this.roomId,
    this.token,
  });

  final String callId;
  final String callerName;
  final CallType type;
  final String? roomId;
  final String? token;

  /// Pushes carry a `data` map, whose key spelling depends on the sender. Look
  /// for every plausible name instead of demanding one exact shape: a silently
  /// dropped incoming call is the worst possible failure here.
  static IncomingCallPush? fromMessage(RemoteMessage message) {
    final Map<String, dynamic> data = message.data;
    final String? callId = _string(data, const <String>['call_id', 'callId', 'id']);
    if (callId == null) return null;
    return IncomingCallPush(
      callId: callId,
      callerName:
          _string(data, const <String>['caller_name', 'callerName', 'from_name']) ??
              message.notification?.title ??
              'Incoming call',
      type: CallType.parse(_string(data, const <String>['call_type', 'callType', 'type'])),
      roomId: _string(data, const <String>['room_id', 'roomId']),
      token: _string(data, const <String>['token', 'zego_token', 'room_token']),
    );
  }

  static String? _string(Map<String, dynamic> data, List<String> keys) {
    for (final String key in keys) {
      final Object? value = data[key];
      if (value is String && value.isNotEmpty) return value;
    }
    return null;
  }
}

/// FCM: the phone's return address for incoming calls.
///
/// This app does not draw its own notification from a background message; the
/// backend sends the notification payload, and tapping it opens this app with
/// [onOpenedCall]. A push that arrives while the app is in the foreground is
/// surfaced as an in-app incoming-call banner instead of a notification, which
/// is what a call app should do.
class PushService {
  final StreamController<String> _tokens = StreamController<String>.broadcast();
  final StreamController<IncomingCallPush> _opened = StreamController<IncomingCallPush>.broadcast();

  bool _initialized = false;

  /// The current FCM token, or null when push is unavailable (no Play Services,
  /// permission denied, non-mobile platform, Firebase misconfigured).
  String? token;

  Stream<String> get tokenUpdates => _tokens.stream;
  Stream<IncomingCallPush> get openedCalls => _opened.stream;

  /// Safe to call on every start; does nothing the second time.
  Future<String?> initialize() async {
    if (_initialized) return token;
    if (kIsWeb || (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS)) {
      return null;
    }

    try {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

      final FirebaseMessaging messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(alert: true, badge: true, sound: true);

      // ignore: deprecated_member_use
      token = await messaging.getToken();
      if (token != null) _tokens.add(token!);

      // ignore: deprecated_member_use
      messaging.onTokenRefresh.listen((String refreshed) {
        token = refreshed;
        _tokens.add(refreshed);
      });

      // Foreground and tapped-notification paths both mean "someone is calling".
      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        debugPrint('Foreground push: ${message.data}');
        final IncomingCallPush? call = IncomingCallPush.fromMessage(message);
        if (call != null) _opened.add(call);
      });
      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        final IncomingCallPush? call = IncomingCallPush.fromMessage(message);
        if (call != null) _opened.add(call);
      });

      final RemoteMessage? initial = await messaging.getInitialMessage();
      if (initial != null) {
        final IncomingCallPush? call = IncomingCallPush.fromMessage(initial);
        if (call != null) {
          // The app is still building its first frame; let the shell mount.
          Timer(const Duration(milliseconds: 600), () => _opened.add(call));
        }
      }

      _initialized = true;
      return token;
    } on FirebaseException catch (error) {
      debugPrint('Push disabled: ${error.message}');
      return null;
    } catch (error) {
      debugPrint('Push disabled: $error');
      return null;
    }
  }
}
