import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/sensor_models.dart';
import '../services/sensor_service.dart';
import '../widgets/lesson_scaffold.dart';

/// Lesson 7 — detecting a shake is a threshold plus a re-arm rule.
class Lesson07Shake extends StatefulWidget {
  const Lesson07Shake({super.key});

  @override
  State<Lesson07Shake> createState() => _Lesson07ShakeState();
}

class _Lesson07ShakeState extends State<Lesson07Shake> {
  final SensorService _service = SensorService();

  StreamSubscription<VectorReading>? _sub;
  bool _running = false;
  String? _error;

  double _threshold = 25;
  double _magnitude = 0;
  double _peak = 0;
  int _shakes = 0;
  DateTime? _lastShake;

  /// Only an *armed* detector can count a shake. It disarms on the first sample
  /// above the threshold and re-arms once the magnitude drops well below it.
  bool _armed = true;

  void _start() {
    setState(() {
      _running = true;
      _error = null;
    });
    _sub = _service.accelerometer().listen(_onReading, onError: _onError);
  }

  void _onReading(VectorReading reading) {
    final double magnitude = reading.magnitude;
    final DateTime now = DateTime.now();
    final bool tooSoon =
        _lastShake != null &&
        now.difference(_lastShake!) < const Duration(milliseconds: 400);

    if (_armed && magnitude > _threshold && !tooSoon) {
      _armed = false;
      _shakes++;
      _lastShake = now;
    } else if (!_armed && magnitude < _threshold * 0.6) {
      // Hysteresis: 60% of the threshold, not 100%. With a single threshold the
      // value flickers around it and one shake counts five times.
      _armed = true;
    }

    setState(() {
      _magnitude = magnitude;
      _peak = math.max(_peak, magnitude);
    });
  }

  void _onError(Object error) {
    if (!mounted) return;
    setState(() {
      _running = false;
      _error = '$error';
    });
    _sub?.cancel();
    _sub = null;
  }

  Future<void> _stop() async {
    await _sub?.cancel();
    _sub = null;
    if (!mounted) return;
    setState(() => _running = false);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return LessonScaffold(
      title: '7 · Shake detection',
      summary:
          'The accelerometer vector length is ~9.81 at rest and jumps when you '
          'shake. A threshold finds the jump; a re-arm rule makes it count once.',
      channelName: SensorService.accelerometerChannelName,
      content: <Widget>[
        Row(
          children: <Widget>[
            FilledButton.icon(
              onPressed: _running ? _stop : _start,
              icon: Icon(_running ? Icons.stop : Icons.play_arrow),
              label: Text(_running ? 'Stop' : 'Start'),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: () => setState(() {
                _shakes = 0;
                _peak = 0;
                _lastShake = null;
              }),
              child: const Text('Reset counter'),
            ),
          ],
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: 8),
          Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
        ],
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Text(
              '$_shakes',
              style: theme.textTheme.displaySmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('shakes', style: theme.textTheme.titleMedium),
            ),
          ],
        ),
        Text(
          'last: ${_lastShake == null ? '—' : '${DateTime.now().difference(_lastShake!).inSeconds}s ago'}'
          '   ·   peak ${_peak.toStringAsFixed(1)} m/s²'
          '   ·   detector ${_armed ? 'armed' : 'waiting for quiet'}',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        LinearProgressIndicator(
          value: (_magnitude / _threshold).clamp(0.0, 1.0),
          minHeight: 10,
        ),
        const SizedBox(height: 6),
        Text(
          '|a| ${_magnitude.toStringAsFixed(2)} m/s² '
          '(${(_magnitude / 9.80665).toStringAsFixed(2)} g)  ·  '
          'threshold ${_threshold.toStringAsFixed(0)} m/s²',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 4),
        Slider(
          value: _threshold,
          min: 12,
          max: 45,
          divisions: 33,
          label: '${_threshold.toStringAsFixed(0)} m/s²',
          onChanged: (double value) => setState(() => _threshold = value),
        ),
      ],
      howItWorks: const <String>[
        'magnitude = sqrt(x² + y² + z²). At rest this is gravity (9.81); a shake adds acceleration on top of it.',
        'A shake is "magnitude above threshold". 25 m/s² is about 2.5 g, hard enough that walking does not trigger it.',
        'On the first sample over the threshold the detector disarms and the counter increments — that disarmed state is what stops one shake counting many times.',
        'It re-arms only after the magnitude falls below 60% of the threshold. The gap between the two levels is hysteresis, and it is why the value can hover at the threshold without spam.',
        'A 400 ms minimum interval is the second guard: even a clean re-arm cannot produce two counts from one flick.',
      ],
      commonMistakes: const <String>[
        'Using a single threshold with no re-arm: the value crosses it on every sample of one shake and the counter explodes.',
        'Forgetting gravity: threshold on |a| including gravity, or subtract 9.81 — but be consistent, or the same shake counts differently in portrait and landscape.',
        'Setting the threshold too low (~11 m/s²): every step the user takes becomes a shake.',
        'Reading only the x axis: a shake along another axis is invisible.',
        'Counting in the painter or in build(): the counter then depends on how often the UI rebuilds, not on the data.',
      ],
      tryItYourself: const <String>[
        'Drop the threshold to 12 and walk with the phone in your hand — that is how false positives look.',
        'Remove the hysteresis branch (re-arm immediately) and shake once: the counter climbs into the dozens.',
        'Add a "double shake" gesture: store the last shake time and count patterns within 800 ms instead of single events.',
      ],
    );
  }
}
