import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/call_models.dart';
import '../services/call_platform_service.dart';
import '../widgets/lesson_scaffold.dart';
import '../widgets/output_card.dart';

/// Lesson 14: the notification that becomes a screen.
///
/// Fires a real full-screen-intent notification. Locked device → the call screen
/// appears. Unlocked device → the system shows a heads-up banner instead, and
/// that difference is the lesson, not a bug.
class Lesson14FullScreenIntent extends StatefulWidget {
  const Lesson14FullScreenIntent({super.key});

  @override
  State<Lesson14FullScreenIntent> createState() => _Lesson14FullScreenIntentState();
}

class _Lesson14FullScreenIntentState extends State<Lesson14FullScreenIntent> {
  static const CallRequest _demoCaller = CallRequest(
    callerName: 'Meera Iyer',
    callerHandle: '+91 90000 12345',
  );

  final CallPlatformService _service = CallPlatformService();
  final List<String> _log = <String>[];
  StreamSubscription<CallEvent>? _subscription;
  CallStatus? _status;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (!CallPlatformService.isSupported) return;
    _subscription = _service.events.listen(
      (CallEvent event) => _append('event ← ${event.label}'),
    );
    _refreshStatus();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  void _append(String line) {
    if (!mounted) return;
    setState(() {
      _log.insert(0, line);
      if (_log.length > 8) {
        _log.removeLast();
      }
    });
  }

  Future<void> _refreshStatus() async {
    if (!CallPlatformService.isSupported) return;
    try {
      final CallStatus status = await _service.status();
      if (!mounted) return;
      setState(() => _status = status);
    } on PlatformException catch (error) {
      _append('status failed: ${error.code} ${error.message}');
    }
  }

  Future<void> _send() async {
    setState(() => _busy = true);
    try {
      final bool sent = await _service.triggerIncomingCall(_demoCaller);
      _append('triggerIncomingCall → $sent · notification posted, service started');
      await _refreshStatus();
    } on PlatformException catch (error) {
      _append('PlatformException ${error.code}: ${error.message}');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _requestNotifications() async {
    await _service.requestNotificationPermission();
    _append('POST_NOTIFICATIONS requested — re-read the status when you come back');
  }

  Future<void> _openFsiSettings() async {
    await _service.openFullScreenIntentSettings();
    _append('Opened the full-screen intent settings screen');
  }

  List<String> get _statusLines {
    final CallStatus? status = _status;
    if (status == null) {
      return <String>['tap "Re-read status"'];
    }
    return <String>[
      'canUseFullScreenIntent  ${status.canUseFullScreenIntent}   ← Android 14+ special access',
      'notificationsEnabled    ${status.notificationsEnabled}',
      status.isReady
          ? 'READY: locked device shows the native call screen'
          : 'NOT READY: the notification will not become a screen',
    ];
  }

  @override
  Widget build(BuildContext context) {
    return LessonScaffold(
      title: '14 · Full-screen intent',
      summary:
          'One notification line turns a call alert into your native screen: setFullScreenIntent(pendingIntent, true). '
          'Android only honours it when the device is locked or off — unlocked, you get a heads-up banner by design.',
      channelName: CallPlatformService.channelName,
      content: <Widget>[
        OutputCard(title: 'Permission status', lines: _statusLines),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _busy ? null : _send,
          icon: const Icon(Icons.notifications_active),
          label: const Text('Send incoming call (full-screen intent)'),
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            Expanded(
              child: OutlinedButton(
                onPressed: _refreshStatus,
                child: const Text('Re-read status'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: _requestNotifications,
                child: const Text('Allow notifications'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: _openFsiSettings,
          child: const Align(
            alignment: Alignment.centerLeft,
            child: Text('Open full-screen intent settings (Android 14+)'),
          ),
        ),
        const SizedBox(height: 12),
        OutputCard(title: 'Call events', lines: _log),
      ],
      howItWorks: const <String>[
        'The notification is built with CATEGORY_CALL, IMPORTANCE_HIGH, setOngoing(true) and setFullScreenIntent(pendingIntent, true). The PendingIntent opens CallActivity.kt.',
        'Locked or screen-off: the system launches the Activity immediately, replacing the lockscreen. This is the only supported way to reach the screen from the background.',
        'Unlocked and in use: the system deliberately shows a heads-up notification instead. Tapping it opens the same Activity. A full takeover on an unlocked device needs an overlay window (SYSTEM_ALERT_WINDOW) and a Play policy review.',
        'Android 14+ makes USE_FULL_SCREEN_INTENT a special app access permission. Only calling/alarm apps get it automatically; everyone else must be sent to ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, which is what the button above does.',
        'The channel is created with setSound(null, null) because CallService plays the ringtone itself. Otherwise the phone rings twice.',
      ],
      commonMistakes: const <String>[
        'Testing on an unlocked emulator and concluding it is broken. Lock the screen (power button) and send again — that is the scenario FSI exists for.',
        'Using IMPORTANCE_DEFAULT for the channel: full-screen intents are ignored on low-importance channels.',
        'Not checking canUseFullScreenIntent() on Android 14+: the notification silently degrades to a banner and looks like a native bug.',
        'Forgetting FLAG_IMMUTABLE on the PendingIntent (crash on Android 12+) or FLAG_UPDATE_CURRENT (replays the first caller name forever, because the request code is reused).',
        'Assuming the app is running when this fires. It usually is not — lesson 16 covers that.',
      ],
      tryItYourself: const <String>[
        'Raise the channel importance to DEFAULT in CallNotifications.kt, uninstall the app (channels are immutable) and send again: no screen.',
        'Revoke "full screen intents" in Settings → Special app access and send again: banner only. The status card should flip to NOT READY.',
      ],
    );
  }
}
