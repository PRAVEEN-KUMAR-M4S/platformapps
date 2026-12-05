import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/sensor_models.dart';
import '../services/sensor_service.dart';
import '../widgets/lesson_scaffold.dart';

/// Lesson 9 — a hardware counter plus a permission plus persistence.
class Lesson09Steps extends StatefulWidget {
  const Lesson09Steps({super.key});

  @override
  State<Lesson09Steps> createState() => _Lesson09StepsState();
}

class _Lesson09StepsState extends State<Lesson09Steps> {
  final SensorService _service = SensorService();

  StreamSubscription<StepReading>? _sub;
  StepReading? _reading;
  bool _running = false;
  bool _available = false;
  bool _permission = true;
  bool _asking = false;
  String? _error;

  /// Daily count when the subscription started; the difference is this session.
  int _sessionBase = 0;
  int _sessionSteps = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final Map<String, bool> available = await _service.availability();
      final bool permission = await _service.hasActivityPermission();
      final StepReading reading = await _service.dailySteps();
      if (!mounted) return;
      setState(() {
        _available = available['stepCounter'] ?? false;
        _permission = permission;
        _reading = reading;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = '$error');
    }
  }

  Future<void> _start() async {
    if (!_available) {
      setState(
        () => _error = 'No step counter on this device (common on emulators).',
      );
      return;
    }
    if (!_permission) {
      setState(() => _asking = true);
      final bool granted = await _service.requestActivityPermission();
      if (!mounted) return;
      setState(() {
        _asking = false;
        _permission = granted;
      });
      if (!granted) {
        setState(
          () => _error =
              'ACTIVITY_RECOGNITION denied. The sensor registers but sends no '
              'events until it is granted in system settings.',
        );
        return;
      }
    }

    setState(() {
      _running = true;
      _error = null;
      _sessionSteps = 0;
      _sessionBase = _reading?.daily ?? 0;
    });
    _sub = _service.stepCounter().listen((StepReading reading) {
      setState(() {
        _reading = reading;
        _sessionSteps = math.max(0, reading.daily - _sessionBase);
      });
    }, onError: (Object error) {
      if (!mounted) return;
      setState(() {
        _running = false;
        _error = '$error';
      });
      _sub?.cancel();
      _sub = null;
    });
  }

  Future<void> _stop() async {
    await _sub?.cancel();
    _sub = null;
    if (!mounted) return;
    setState(() => _running = false);
  }

  Future<void> _reset() async {
    try {
      final StepReading reading = await _service.resetDailySteps();
      if (!mounted) return;
      setState(() {
        _reading = reading;
        _sessionBase = 0;
        _sessionSteps = 0;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = '$error');
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final StepReading? reading = _reading;
    return LessonScaffold(
      title: '9 · Step counter',
      summary:
          'TYPE_STEP_COUNTER counts since boot, so the daily number is built by '
          'differencing the counter and persisting the result natively.',
      channelName:
          '${SensorService.stepCounterChannelName}  ·  '
          '${SensorService.channelName} (dailySteps / resetDailySteps)',
      content: <Widget>[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            Chip(
              avatar: Icon(
                _available ? Icons.check_circle : Icons.block,
                size: 18,
              ),
              label: Text(_available ? 'sensor present' : 'sensor missing'),
            ),
            Chip(
              avatar: Icon(
                _permission ? Icons.lock_open : Icons.lock,
                size: 18,
              ),
              label: Text(
                _permission ? 'ACTIVITY_RECOGNITION ok' : 'permission needed',
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Text(
              '${reading?.daily ?? 0}',
              style: theme.textTheme.displayMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text('steps today', style: theme.textTheme.titleMedium),
            ),
          ],
        ),
        Text(
          'session $_sessionSteps  ·  raw since boot ${reading?.raw ?? -1}  ·  '
          'date ${reading?.date ?? '—'}',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            FilledButton.icon(
              onPressed: _asking ? null : (_running ? _stop : _start),
              icon: Icon(_running ? Icons.stop : Icons.play_arrow),
              label: Text(
                _asking
                    ? 'Asking…'
                    : (_running ? 'Stop counting' : 'Start counting'),
              ),
            ),
            OutlinedButton(
              onPressed: _reset,
              child: const Text('Reset today'),
            ),
          ],
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: 8),
          Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
        ],
        const SizedBox(height: 8),
        Text(
          'Walk a few steps with the phone in your pocket. The counter is lazy: '
          'some devices batch events and deliver them in bursts.',
          style: theme.textTheme.bodySmall,
        ),
      ],
      howItWorks: const <String>[
        'TYPE_STEP_COUNTER is a hardware counter since the last reboot: 12 431 means nothing until you difference it against the previous value.',
        'Kotlin keeps date / daily / lastRaw in SharedPreferences. Each event adds (raw - lastRaw) to today; a reboot makes raw smaller, which re-baselines instead of counting backwards.',
        'A new calendar day resets the daily total to 0 but keeps the baseline, so the first event of the day does not count yesterday’s steps.',
        'Android 10+ gates this sensor behind ACTIVITY_RECOGNITION. The request is a MethodChannel call whose reply is answered later, from onRequestPermissionsResult.',
        'dailySteps() reads the stored total without starting the sensor, which is why the number is there before you press Start.',
      ],
      commonMistakes: const <String>[
        'Showing the raw counter: users see 12 431 "steps" after unlocking their phone once.',
        'Treating raw as monotonic: a reboot resets it, and a naive subtraction goes negative.',
        'Forgetting ACTIVITY_RECOGNITION: registration succeeds, no events arrive, and the bug looks like a broken channel.',
        'Persisting the daily count only in Dart: a background step event, or the app being killed, loses the update.',
        'Expecting continuous updates: on many phones the counter is batched, so 0 steps for ten seconds is normal.',
      ],
      tryItYourself: const <String>[
        'Stop counting, walk, then start again: the daily total jumps because the sensor replays the delta, while the session count does not.',
        'Reboot the phone (or use an emulator snapshot) and watch the raw value collapse without the daily total moving.',
        'Revoke ACTIVITY_RECOGNITION in system settings and press Start: the permission chip turns red and no events arrive — that is the failure mode to design for.',
      ],
    );
  }
}
