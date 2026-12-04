import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/call_models.dart';
import '../services/call_platform_service.dart';
import '../widgets/lesson_scaffold.dart';
import '../widgets/output_card.dart';

/// Lesson 17: the in-call screen and the hand-off back into Flutter.
///
/// Native owns the call and shows its own in-call layout. This screen is the
/// "user opened the app mid-call" case: same state, Flutter rendering.
class Lesson17InCallScreen extends StatefulWidget {
  const Lesson17InCallScreen({super.key});

  @override
  State<Lesson17InCallScreen> createState() => _Lesson17InCallScreenState();
}

class _Lesson17InCallScreenState extends State<Lesson17InCallScreen> {
  static const CallRequest _demoCaller = CallRequest(
    callerName: 'Kabir Shah',
    callerHandle: '+91 93333 22222',
  );

  final CallPlatformService _service = CallPlatformService();
  final List<String> _log = <String>[];
  StreamSubscription<CallEvent>? _subscription;
  Timer? _ticker;

  String? _callId;
  CallState? _state;
  int _startedAt = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (!CallPlatformService.isSupported) return;
    _subscription = _service.events.listen(_onEvent);
    // A 1 s ticker only so the elapsed label moves. A real app would compute the
    // duration from startedAt on build, not poll state.
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _state == CallState.active) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _ticker?.cancel();
    super.dispose();
  }

  void _onEvent(CallEvent event) {
    if (event.callId.isNotEmpty) {
      _callId = event.callId;
    }
    if (mounted) {
      setState(() {
        _state = event.state;
        if (event.state == CallState.active) {
          _startedAt = event.startedAt;
        }
      });
    }
    _append('event ← ${event.label}');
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
      _append('$label → ${error.code}: ${error.message}');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  String get _elapsedLabel {
    if (_startedAt == 0) return '00:00';
    final int seconds =
        ((DateTime.now().millisecondsSinceEpoch - _startedAt) ~/ 1000).clamp(0, 359999);
    return '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  Widget _flutterInCallCard() {
    final bool active = _state == CallState.active;
    if (!active) {
      return const SizedBox.shrink();
    }
    final ThemeData theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      color: theme.colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: <Widget>[
            Text('Flutter in-call view', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            Text(_demoCaller.callerName, style: theme.textTheme.titleMedium),
            Text(_elapsedLabel, style: theme.textTheme.headlineSmall),
            const SizedBox(height: 4),
            Text(
              'Native owns this call. Flutter is only rendering it.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String? callId = _callId;
    return LessonScaffold(
      title: '17 · In-call screen',
      summary:
          'Ringing, answering and the in-call layout are native. Flutter joins only after the call is answered, and it must '
          'render whatever native says instead of keeping its own copy of the call.',
      channelName: CallPlatformService.channelName,
      content: <Widget>[
        _flutterInCallCard(),
        if (_state == CallState.active) const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _busy
              ? null
              : () => _run(() => _service.triggerIncomingCall(_demoCaller), 'triggerIncomingCall'),
          icon: const Icon(Icons.ring_volume),
          label: const Text('Start demo call'),
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            Expanded(
              child: OutlinedButton(
                onPressed: _busy || callId == null
                    ? null
                    : () => _run(() => _service.answer(callId), 'answer'),
                child: const Text('Answer from Dart'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: _busy || callId == null
                    ? null
                    : () => _run(() => _service.end(callId), 'end'),
                child: const Text('End from Dart'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'Answer from the notification first, then come back here: the card above is Flutter '
          'rendering a call that native started while this screen was not even built.',
        ),
        const SizedBox(height: 12),
        OutputCard(
          title: 'Call state',
          lines: <String>[
            'callId  ${callId ?? '—'}',
            'state   ${_state?.name ?? 'none'}',
            'elapsed $_elapsedLabel',
          ],
        ),
        const SizedBox(height: 12),
        OutputCard(title: 'Log', lines: _log),
      ],
      howItWorks: const <String>[
        'The native in-call layout (activity_in_call.xml) is swapped in by CallActivity on the ACTIVE state: one Activity, one lifecycle, two screens.',
        'The elapsed timer is computed from startedAt, which the service resets on answer. A timer that starts when the screen opens would be wrong by however long the ring lasted.',
        '"Open in app" on the native screen launches MainActivity and sets pendingCallId, so Dart knows which call it is looking at.',
        'Flutter never calls "answer" to update its own state — it sends the command and waits for the ACTIVE event. One writer, many readers.',
        'Mute and speaker in the native layout only change labels in this lab: there is no media stream. Wiring real audio is where a self-managed ConnectionService (Telecom) becomes worth the extra work.',
      ],
      commonMistakes: const <String>[
        'Letting Flutter keep a second copy of the call state. It drifts the moment the notification answers a call while the UI is on another screen.',
        'Starting the in-call timer in initState or on the screen opening: wrong duration on every call.',
        'Finishing the Activity to end a call: the service is still running and the next call reuses a dead screen.',
        'Building the call UI as a Flutter route and hoping it can be shown over the lock screen. It cannot — the platform only launches Activities that way.',
      ],
      tryItYourself: const <String>[
        'Add a "hold" action to the native in-call screen and mirror it in this Flutter card: the state has to travel in one direction, native → Dart.',
        'Kill the app mid-call (swipe from recents) and reopen it: the card should still show the live call, rebuilt from the pending snapshot.',
      ],
    );
  }
}
