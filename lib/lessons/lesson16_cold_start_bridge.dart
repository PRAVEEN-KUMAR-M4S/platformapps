import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/call_models.dart';
import '../services/call_platform_service.dart';
import '../widgets/lesson_scaffold.dart';
import '../widgets/output_card.dart';

/// Lesson 16: what happens when the app was not running.
///
/// The interesting case is not "Dart asked for a call". It is "a call arrived,
/// was answered from the notification, and only then did the user open the app".
class Lesson16ColdStartBridge extends StatefulWidget {
  const Lesson16ColdStartBridge({super.key});

  @override
  State<Lesson16ColdStartBridge> createState() => _Lesson16ColdStartBridgeState();
}

class _Lesson16ColdStartBridgeState extends State<Lesson16ColdStartBridge> {
  static const CallRequest _demoCaller = CallRequest(
    callerName: 'Priya Nair',
    callerHandle: '+91 91234 56789',
  );

  final CallPlatformService _service = CallPlatformService();
  final List<String> _log = <String>[];
  StreamSubscription<CallEvent>? _subscription;
  CallSnapshot? _pending;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (!CallPlatformService.isSupported) return;
    // Attaching immediately is what flushes the events buffered while this
    // screen did not exist. Watch the first lines: they are history, not live.
    _subscription = _service.events.listen(
      (CallEvent event) => _append('event ← ${event.label}'),
    );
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
      if (_log.length > 10) {
        _log.removeLast();
      }
    });
  }

  Future<void> _start() async {
    setState(() => _busy = true);
    try {
      await _service.triggerIncomingCall(_demoCaller);
      _append('triggerIncomingCall → ring, answer or decline from the notification');
    } on PlatformException catch (error) {
      _append('triggerIncomingCall → ${error.code}: ${error.message}');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _readPending() async {
    setState(() => _busy = true);
    try {
      final CallSnapshot? pending = await _service.consumePendingCall();
      if (!mounted) return;
      setState(() => _pending = pending);
      _append(
        pending == null
            ? 'consumePendingCall → null (nothing unresolved)'
            : 'consumePendingCall → ${pending.callerName} · ${pending.state.name}',
      );
    } on PlatformException catch (error) {
      _append('consumePendingCall → ${error.code}: ${error.message}');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  List<String> get _pendingLines {
    final CallSnapshot? pending = _pending;
    if (pending == null) {
      return <String>['not read yet'];
    }
    return <String>[
      'callId      ${pending.callId}',
      'caller      ${pending.callerName} (${pending.callerHandle})',
      'state       ${pending.state.name}',
      'startedAt   ${DateTime.fromMillisecondsSinceEpoch(pending.startedAt)}',
      'elapsed     ${pending.elapsedLabel}',
    ];
  }

  @override
  Widget build(BuildContext context) {
    return LessonScaffold(
      title: '16 · Cold start & bridge',
      summary:
          'The call can be answered while the Dart isolate does not exist. Native keeps the truth in SharedPreferences, '
          'EventChannel buffers what happened, and invokeMethod gives the app the unresolved call when it finally starts.',
      channelName: CallPlatformService.eventChannelName,
      content: <Widget>[
        FilledButton.icon(
          onPressed: _busy ? null : _start,
          icon: const Icon(Icons.notification_important),
          label: const Text('Start demo call'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: _busy ? null : _readPending,
          child: const Align(
            alignment: Alignment.centerLeft,
            child: Text('Read the call the app missed (consumePendingCall)'),
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Full test: send a call, answer it from the notification, then open the app. '
          'The event log below is rebuilt from the native buffer.',
        ),
        const SizedBox(height: 12),
        OutputCard(title: 'Pending call', lines: _pendingLines),
        const SizedBox(height: 12),
        OutputCard(title: 'Event log (oldest at the bottom)', lines: _log),
      ],
      howItWorks: const <String>[
        'Two SharedPreferences keys: the active call (cleared when it ends) and the last finished call. Without the second one, every cold start after a call correctly finds nothing and incorrectly loses the outcome.',
        'EventChannel events are buffered when no listener is attached and flushed on onListen, plus a snapshot of the current call. That is why a ring→answer→open-app sequence is not silent.',
        'consumePendingCall returns the live call if there is one, otherwise the active call from prefs, otherwise the last finished call. It is a snapshot, not a stream, so the app can navigate once.',
        'The pending call id is what a real app would use to deep-link into the right call screen after the process was recreated.',
        'A force-stopped app receives nothing at all: Android clears the notification and blocks push delivery until the user opens the app again. Show that in your UI instead of pretending it works.',
      ],
      commonMistakes: const <String>[
        'Keeping call state only in a Dart singleton or in native memory: both are gone when the process is killed exactly when the call matters.',
        'Emitting the event only when a listener exists: the app then believes the call never happened. Buffering is the fix, and it is three lines.',
        'Clearing the active call without saving the outcome first: the screen shows "no call" after the user answered one.',
        'Assuming the notification will be delivered to a killed app on a device with aggressive battery management. It often is not — test on a real OEM device, not only an emulator.',
      ],
      tryItYourself: const <String>[
        'Comment out the buffering branch in CallBridge.kt, kill the app, answer from the notification, then open the app: nothing in the log. Restore it and repeat.',
        'Add answeredAt to CallSession and show the total call duration in the pending read-out.',
      ],
    );
  }
}
