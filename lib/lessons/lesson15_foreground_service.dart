import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/call_models.dart';
import '../services/call_platform_service.dart';
import '../widgets/lesson_scaffold.dart';
import '../widgets/output_card.dart';

/// Lesson 15: the foreground service that actually owns the call.
///
/// Start a demo call, then swipe the app away from recents: the ringtone and the
/// notification keep going, because the Activity was never the owner.
class Lesson15ForegroundService extends StatefulWidget {
  const Lesson15ForegroundService({super.key});

  @override
  State<Lesson15ForegroundService> createState() => _Lesson15ForegroundServiceState();
}

class _Lesson15ForegroundServiceState extends State<Lesson15ForegroundService> {
  static const CallRequest _demoCaller = CallRequest(
    callerName: 'Rohan Mehta',
    callerHandle: '+91 98888 77777',
  );

  final CallPlatformService _service = CallPlatformService();
  final List<String> _log = <String>[];
  StreamSubscription<CallEvent>? _subscription;
  String? _callId;
  CallState? _state;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (!CallPlatformService.isSupported) return;
    _subscription = _service.events.listen(_onEvent);
    _readCurrentCall();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  void _onEvent(CallEvent event) {
    // Track the id locally so Answer/Decline can name the call. In a real app
    // this would come from your signalling layer, not from the UI.
    if (event.callId.isNotEmpty) {
      _callId = event.callId;
    }
    if (mounted) {
      setState(() => _state = event.state);
    }
    _append('event ← ${event.label}');
  }

  Future<void> _readCurrentCall() async {
    try {
      final CallSnapshot? snapshot = await _service.currentCall();
      if (!mounted || snapshot == null) return;
      setState(() {
        _callId = snapshot.callId;
        _state = snapshot.state;
      });
      _append('currentCall → ${snapshot.callerName} · ${snapshot.state.name}');
    } on PlatformException catch (error) {
      _append('currentCall failed: ${error.code}');
    }
  }

  void _append(String line) {
    if (!mounted) return;
    setState(() {
      _log.insert(0, line);
      if (_log.length > 10) {
        _log.removeLast();
      }
    });
  }

  Future<void> _run(Future<bool> Function() action, String label) async {
    setState(() => _busy = true);
    try {
      final bool ok = await action();
      _append('$label → $ok');
    } on PlatformException catch (error) {
      _append('$label → PlatformException ${error.code}: ${error.message}');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final String? callId = _callId;
    return LessonScaffold(
      title: '15 · Foreground service',
      summary:
          'The ringtone, the timeout and the notification belong to a foreground service with type "phoneCall". '
          'Dart starts it and can stop it; the call survives the Activity, the task swipe and the Flutter engine dying.',
      channelName: CallPlatformService.channelName,
      content: <Widget>[
        OutputCard(
          title: 'Call state',
          lines: <String>[
            'callId  ${callId ?? '—'}',
            'state   ${_state?.name ?? 'none'}',
            'now swipe this app away from recents and watch the ringtone continue',
          ],
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _busy
              ? null
              : () => _run(() => _service.triggerIncomingCall(_demoCaller), 'triggerIncomingCall'),
          icon: const Icon(Icons.phone_callback),
          label: const Text('Start demo call (rings 45 s)'),
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            Expanded(
              child: OutlinedButton(
                onPressed: _busy || callId == null
                    ? null
                    : () => _run(() => _service.decline(callId), 'decline'),
                child: const Text('Decline'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: _busy || callId == null
                    ? null
                    : () => _run(() => _service.end(callId), 'end'),
                child: const Text('End'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        OutputCard(title: 'Log', lines: _log),
      ],
      howItWorks: const <String>[
        'startForegroundService() gives the service about 5 s to call startForeground() with the incoming-call notification, or the system kills the process with a RemoteServiceException.',
        'foregroundServiceType="phoneCall" is the only type allowed for a call that outlives its UI. It requires FOREGROUND_SERVICE_PHONE_CALL and either MANAGE_OWN_CALLS or the default-dialer role — that is why both are in the manifest.',
        'The service owns the state machine: RINGING → (answer) → ACTIVE → (end) ENDED, or RINGING → DECLINED / MISSED. CallActivity only renders what the service publishes.',
        'A partial wake lock keeps the CPU alive while the screen is off so the ringtone is not cut short; the Activity turns the screen on when the full-screen intent lands.',
        'The 45 s timeout is derived from expiresAt, not from a fresh countdown, so a recreated service still marks the call missed at the right time.',
      ],
      commonMistakes: const <String>[
        'Calling startService() from the background instead of startForegroundService(): BackgroundServiceStartNotAllowedException on Android 12+.',
        'Doing the ringtone setup before startForeground(): slow startup plus the 5 s deadline equals a crash in the field.',
        'Playing a ringtone *and* leaving the notification channel with a sound: two ringtones, slightly out of sync.',
        'Ending the call by stopping the Activity: the service keeps running, the notification stays, and the next call collides with the dead one.',
        'Declaring phoneCall without MANAGE_OWN_CALLS: startForeground throws on Android 14+ and the call never appears.',
      ],
      tryItYourself: const <String>[
        'Raise RING_TIMEOUT_MS to 5 minutes, start a call, and check adb shell dumpsys activity services | grep CallService while it rings.',
        'Remove the wake-lock and let the screen turn off: on many devices the ringtone is cut short when the CPU sleeps.',
      ],
    );
  }
}
