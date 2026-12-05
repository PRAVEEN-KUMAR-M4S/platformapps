import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/sensor_models.dart';
import '../services/sensor_service.dart';
import '../widgets/lesson_scaffold.dart';

/// Lesson 8 — the magnetometer gives a direction, the accelerometer makes it
/// correct when the phone is tilted.
class Lesson08Compass extends StatefulWidget {
  const Lesson08Compass({super.key});

  @override
  State<Lesson08Compass> createState() => _Lesson08CompassState();
}

class _Lesson08CompassState extends State<Lesson08Compass> {
  final SensorService _service = SensorService();

  StreamSubscription<VectorReading>? _accelSub;
  StreamSubscription<VectorReading>? _magSub;

  VectorReading? _accel;
  VectorReading? _magnetometer;
  DateTime? _accelAt;
  DateTime? _magnetometerAt;

  bool _running = false;
  String? _error;
  bool _hasFix = false;
  double _rawHeading = 0;
  double _heading = 0;

  void _start() {
    setState(() {
      _running = true;
      _error = null;
    });
    _accelSub = _service.accelerometer().listen((VectorReading reading) {
      _accel = reading;
      _accelAt = DateTime.now();
      _recompute();
    }, onError: _onError);
    _magSub = _service.magnetometer().listen((VectorReading reading) {
      _magnetometer = reading;
      _magnetometerAt = DateTime.now();
      _recompute();
    }, onError: _onError);
  }

  void _onError(Object error) {
    if (!mounted) return;
    setState(() {
      _running = false;
      _error = '$error';
    });
    _accelSub?.cancel();
    _magSub?.cancel();
    _accelSub = null;
    _magSub = null;
  }

  Future<void> _stop() async {
    await _accelSub?.cancel();
    await _magSub?.cancel();
    _accelSub = null;
    _magSub = null;
    if (!mounted) return;
    setState(() => _running = false);
  }

  void _recompute() {
    final VectorReading? accel = _accel;
    final VectorReading? mag = _magnetometer;
    final DateTime? accelAt = _accelAt;
    final DateTime? magAt = _magnetometerAt;
    if (accel == null || mag == null || accelAt == null || magAt == null) {
      return;
    }

    // A heading needs *both* vectors from the same moment. If either stream has
    // gone quiet the combination is meaningless, so skip instead of drawing.
    final DateTime now = DateTime.now();
    if (now.difference(accelAt) > const Duration(seconds: 1) ||
        now.difference(magAt) > const Duration(seconds: 1)) {
      return;
    }

    // Tilt compensation, the same idea as Android's getRotationMatrix():
    // cross the magnetic vector with gravity to project it onto the horizontal
    // plane, then read the angle of that projection.
    final double hx = mag.y * accel.z - mag.z * accel.y;
    final double hy = mag.z * accel.x - mag.x * accel.z;
    if (hx == 0 && hy == 0) return;

    double heading = math.atan2(hy, hx) * 180 / math.pi;
    if (heading < 0) heading += 360;

    // Smooth on the circle: from 359° to 1° is 2°, not -358°. Averaging the raw
    // numbers would spin the needle the long way round.
    final double delta = ((heading - _heading + 540) % 360) - 180;
    setState(() {
      _rawHeading = heading;
      _heading = (_heading + delta * 0.25 + 360) % 360;
      _hasFix = true;
    });
  }

  String get _cardinal {
    const List<String> names = <String>[
      'N',
      'NE',
      'E',
      'SE',
      'S',
      'SW',
      'W',
      'NW',
    ];
    final int index = (((_heading + 22.5) % 360) ~/ 45).toInt();
    return names[index % 8];
  }

  @override
  void dispose() {
    _accelSub?.cancel();
    _magSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return LessonScaffold(
      title: '8 · Digital compass',
      summary:
          'Magnetometer for north, accelerometer to remove the tilt, atan2 for '
          'the angle. Two streams, one derived value.',
      channelName:
          '${SensorService.magnetometerChannelName}  ·  '
          '${SensorService.accelerometerChannelName}',
      content: <Widget>[
        Center(
          child: SizedBox(
            width: 260,
            height: 260,
            child: CustomPaint(
              painter: _CompassPainter(
                heading: _heading,
                outline: theme.colorScheme.outline,
                needle: theme.colorScheme.error,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: Text(
            _hasFix ? '${_heading.toStringAsFixed(0)}° $_cardinal' : '—',
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.bold,
              fontFamily: 'monospace',
            ),
          ),
        ),
        const SizedBox(height: 4),
        Center(
          child: Text(
            'raw ${_rawHeading.toStringAsFixed(0)}°  ·  '
            'accuracy ${sensorAccuracyLabel(_magnetometer?.accuracy ?? SensorAccuracy.unknown)}',
            style: theme.textTheme.bodySmall,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'mag  x ${(_magnetometer?.x ?? 0).toStringAsFixed(1)}  '
          'y ${(_magnetometer?.y ?? 0).toStringAsFixed(1)}  '
          'z ${(_magnetometer?.z ?? 0).toStringAsFixed(1)} µT\n'
          'accel  x ${(_accel?.x ?? 0).toStringAsFixed(1)}  '
          'y ${(_accel?.y ?? 0).toStringAsFixed(1)}  '
          'z ${(_accel?.z ?? 0).toStringAsFixed(1)} m/s²',
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
        ),
        const SizedBox(height: 12),
        Row(
          children: <Widget>[
            FilledButton.icon(
              onPressed: _running ? _stop : _start,
              icon: Icon(_running ? Icons.stop : Icons.play_arrow),
              label: Text(_running ? 'Stop' : 'Start'),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Unreliable? Move the phone in a figure 8 — the magnetometer '
                'calibrates from the motion.',
                style: TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: 8),
          Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
        ],
      ],
      howItWorks: const <String>[
        'The magnetometer measures the Earth field on three axes. Flat and pointing north it is roughly (0, 20, -40) µT — no single axis is the heading.',
        'Crossing the magnetic vector with gravity (mx, my, mz × ax, ay, az) removes the part of the field that comes from the phone being tilted.',
        'heading = atan2(hy, hx) turns the horizontal projection into an angle; add 360 when negative so the UI shows 0–359.',
        'Both streams feed one derived value: each new reading recomputes the heading, so the needle follows whichever sensor updated last.',
        'The compass card is painted rotated by -heading, which is why north sits under the fixed pointer when you face north.',
      ],
      commonMistakes: const <String>[
        'atan2 of a single axis (usually atan2(y, x) of the raw field): correct only when the phone is perfectly flat, wrong the moment you tilt it.',
        'Averaging headings arithmetically: 359° and 1° average to 180°. Normalise the difference into -180…180 first.',
        'Ignoring accuracy: an UNRELIABLE magnetometer gives a heading that swings wildly — show it, do not hide it.',
        'Assuming magnetic north is true north: declination is 0–20° depending on where you are; a real app adds it.',
        'Reading one sensor at 50 Hz and the other at 1 Hz: the pair is then minutes apart in meaning. Check timestamps before combining.',
      ],
      tryItYourself: const <String>[
        'Replace the cross product with atan2(-mag.y, mag.x) and lay the phone flat: the two agree. Now tilt it 45° and compare.',
        'Slow the smoothing (0.25 → 0.05) and spin the phone: the needle lags, which is the price of stability.',
        'Add a calibration offset: point the phone at a known north, read the heading, and subtract it — that is what "set north" does in real apps.',
      ],
    );
  }
}

class _CompassPainter extends CustomPainter {
  const _CompassPainter({
    required this.heading,
    required this.outline,
    required this.needle,
  });

  final double heading;
  final Color outline;
  final Color needle;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = size.center(Offset.zero);
    final double radius = size.shortestSide / 2 - 8;

    canvas.drawCircle(
      center,
      radius,
      Paint()..color = outline.withValues(alpha: 0.05),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = outline.withValues(alpha: 0.45),
    );

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-heading * math.pi / 180);

    for (int i = 0; i < 72; i++) {
      final double angle = i * 5 * math.pi / 180;
      final bool major = i % 6 == 0;
      final double inner = major ? radius - 12 : radius - 6;
      canvas.drawLine(
        Offset(math.sin(angle) * inner, -math.cos(angle) * inner),
        Offset(math.sin(angle) * (radius - 2), -math.cos(angle) * (radius - 2)),
        Paint()
          ..color = outline.withValues(alpha: major ? 0.8 : 0.35)
          ..strokeWidth = major ? 2 : 1,
      );
    }

    const Map<String, double> labels = <String, double>{
      'N': 0,
      'E': 90,
      'S': 180,
      'W': 270,
    };
    for (final MapEntry<String, double> entry in labels.entries) {
      final double angle = entry.value * math.pi / 180;
      final Offset position = Offset(
        math.sin(angle) * radius * 0.76,
        -math.cos(angle) * radius * 0.76,
      );
      final TextPainter painter = TextPainter(
        text: TextSpan(
          text: entry.key,
          style: TextStyle(
            color: entry.key == 'N' ? needle : outline,
            fontSize: 15,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(
        canvas,
        position - Offset(painter.width / 2, painter.height / 2),
      );
    }
    canvas.restore();

    // Fixed pointer: whichever label sits under it is the direction you face.
    final Path pointer = Path()
      ..moveTo(center.dx, center.dy - radius * 0.72)
      ..lineTo(center.dx - 7, center.dy - radius * 0.9)
      ..lineTo(center.dx + 7, center.dy - radius * 0.9)
      ..close();
    canvas.drawPath(pointer, Paint()..color = needle.withValues(alpha: 0.7));
    canvas.drawCircle(center, 4, Paint()..color = outline);
  }

  @override
  bool shouldRepaint(covariant _CompassPainter oldDelegate) =>
      oldDelegate.heading != heading;
}
