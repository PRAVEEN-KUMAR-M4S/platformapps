import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/sensor_models.dart';
import '../services/sensor_service.dart';
import '../widgets/lesson_scaffold.dart';

/// Lesson 6 — turn raw gravity into two angles and draw a bubble.
///
/// All the maths is on the Dart side, which is the point: the channel only ships
/// numbers, the interpretation is ordinary application code.
class Lesson06SpiritLevel extends StatefulWidget {
  const Lesson06SpiritLevel({super.key});

  @override
  State<Lesson06SpiritLevel> createState() => _Lesson06SpiritLevelState();
}

class _Lesson06SpiritLevelState extends State<Lesson06SpiritLevel> {
  final SensorService _service = SensorService();

  StreamSubscription<VectorReading>? _sub;
  bool _running = false;
  String? _error;

  /// Gravity estimate, smoothed by a low-pass filter.
  double _gx = 0;
  double _gy = 0;
  double _gz = 9.81;

  /// Calibration offsets, so a table that is not quite flat can read as 0°.
  double _zeroRoll = 0;
  double _zeroPitch = 0;

  /// Rotation around the device's long axis: positive when tilted to the right.
  double get _roll => _rawRoll - _zeroRoll;

  /// Rotation around the short axis: positive when the top edge is raised.
  double get _pitch => _rawPitch - _zeroPitch;

  double get _rawRoll => math.atan2(_gx, _gz) * 180 / math.pi;

  double get _rawPitch => math.atan2(_gy, _gz) * 180 / math.pi;

  bool get _isLevel => _roll.abs() < 1 && _pitch.abs() < 1;

  void _start() {
    setState(() {
      _running = true;
      _error = null;
    });
    _sub = _service.accelerometer().listen((VectorReading reading) {
      // alpha small = heavy smoothing. Gravity changes slowly; hand tremor and
      // sensor noise do not. This is a one-pole low-pass filter.
      const double alpha = 0.15;
      setState(() {
        _gx += alpha * (reading.x - _gx);
        _gy += alpha * (reading.y - _gy);
        _gz += alpha * (reading.z - _gz);
      });
    }, onError: _onError);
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

  void _calibrate() {
    setState(() {
      _zeroRoll = _rawRoll;
      _zeroPitch = _rawPitch;
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color accent = _isLevel
        ? Colors.green
        : (_roll.abs() < 5 && _pitch.abs() < 5
              ? Colors.amber
              : theme.colorScheme.error);

    return LessonScaffold(
      title: '6 · Digital spirit level',
      summary:
          'Gravity tells you which way is down. Two atan2 calls turn that into '
          'roll and pitch, and the bubble is just a circle drawn at those angles.',
      channelName: SensorService.accelerometerChannelName,
      content: <Widget>[
        Center(
          child: SizedBox(
            width: 240,
            height: 240,
            child: CustomPaint(
              painter: _LevelPainter(
                roll: _roll,
                pitch: _pitch,
                accent: accent,
                outline: theme.colorScheme.outline,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: Text(
            _isLevel ? 'LEVEL' : 'not level',
            style: theme.textTheme.headlineSmall?.copyWith(
              color: accent,
              fontWeight: FontWeight.bold,
              letterSpacing: 2,
            ),
          ),
        ),
        const SizedBox(height: 12),
        _AngleRow(label: 'Left / right (roll)', value: _roll),
        _AngleRow(label: 'Front / back (pitch)', value: _pitch),
        const SizedBox(height: 12),
        Row(
          children: <Widget>[
            FilledButton.icon(
              onPressed: _running ? _stop : _start,
              icon: Icon(_running ? Icons.stop : Icons.play_arrow),
              label: Text(_running ? 'Stop' : 'Start'),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: _running ? _calibrate : null,
              child: const Text('Zero here'),
            ),
          ],
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: 8),
          Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
        ],
        const SizedBox(height: 8),
        Text(
          'Raw gravity: ${_gx.toStringAsFixed(2)}, ${_gy.toStringAsFixed(2)}, '
          '${_gz.toStringAsFixed(2)} m/s² — the filter output, not the sensor reading.',
          style: theme.textTheme.bodySmall,
        ),
      ],
      howItWorks: const <String>[
        'At rest the accelerometer measures the reaction to gravity, so a phone lying face up reads about (0, 0, +9.81).',
        'roll = atan2(gx, gz) and pitch = atan2(gy, gz) convert that vector into degrees — the axes are only orthogonal to gravity when the phone is flat, which is why the scale stops at 15°.',
        'A one-pole low-pass filter (g += 0.15 * (reading - g)) removes hand shake before the angles are computed, so the bubble glides instead of jittering.',
        'The bubble is painted at (roll, pitch) / 15° of the radius: no platform code involved, it is a CustomPainter on plain numbers.',
        '"Level" is a tolerance, not an equality: within 1° of both angles, which is roughly the accuracy of consumer accelerometers.',
      ],
      commonMistakes: const <String>[
        'Comparing angles with == 0: sensor noise means level is never exactly zero — pick a tolerance.',
        'Using raw readings without filtering: the bubble vibrates, and users blame the sensor.',
        'Forgetting that gravity is in the signal: a device in free fall reads ~0 and every angle becomes NaN or 0.',
        'Using this formula far from flat: past ~45° the two axes stop being independent. Real spirit levels use the full rotation matrix.',
        'Recomputing angles inside the painter instead of the stream: the painter then runs on every frame, even when no new data arrived.',
      ],
      tryItYourself: const <String>[
        'Raise the tolerance from 1° to 3° and watch how much easier "LEVEL" is to keep.',
        'Log the filter alpha at 0.05 and 0.5: slow and smooth versus fast and twitchy.',
        'Replace atan2 with Android’s getRotationMatrix/getOrientation over a MethodChannel and compare the angles at 45° of tilt.',
      ],
    );
  }
}

class _AngleRow extends StatelessWidget {
  const _AngleRow({required this.label, required this.value});

  final String label;
  final double value;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Text(label, style: theme.textTheme.bodyMedium),
          Text(
            '${value.toStringAsFixed(1)}°',
            style: const TextStyle(fontFamily: 'monospace', fontSize: 14),
          ),
        ],
      ),
    );
  }
}

class _LevelPainter extends CustomPainter {
  const _LevelPainter({
    required this.roll,
    required this.pitch,
    required this.accent,
    required this.outline,
  });

  final double roll;
  final double pitch;
  final Color accent;
  final Color outline;

  static const double _maxAngle = 15;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = size.center(Offset.zero);
    final double radius = size.shortestSide / 2 - 6;

    canvas.drawCircle(
      center,
      radius,
      Paint()..color = outline.withValues(alpha: 0.06),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = outline.withValues(alpha: 0.5),
    );

    final Paint cross = Paint()
      ..color = outline.withValues(alpha: 0.25)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(center.dx - radius, center.dy),
      Offset(center.dx + radius, center.dy),
      cross,
    );
    canvas.drawLine(
      Offset(center.dx, center.dy - radius),
      Offset(center.dx, center.dy + radius),
      cross,
    );

    // The tolerance ring is the 1° circle the bubble must stay inside.
    canvas.drawCircle(
      center,
      radius * (1 / _maxAngle),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = accent,
    );

    final double dx = (roll / _maxAngle).clamp(-1.0, 1.0) * radius * 0.85;
    final double dy = (pitch / _maxAngle).clamp(-1.0, 1.0) * radius * 0.85;
    final Offset bubble = center + Offset(dx, dy);
    canvas.drawCircle(
      bubble,
      radius * 0.16,
      Paint()..color = accent.withValues(alpha: 0.22),
    );
    canvas.drawCircle(bubble, radius * 0.11, Paint()..color = accent);
  }

  @override
  bool shouldRepaint(covariant _LevelPainter oldDelegate) =>
      oldDelegate.roll != roll ||
      oldDelegate.pitch != pitch ||
      oldDelegate.accent != accent;
}
