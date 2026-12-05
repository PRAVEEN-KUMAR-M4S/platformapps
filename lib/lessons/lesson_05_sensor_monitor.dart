import 'dart:async';

import 'package:flutter/material.dart';

import '../models/sensor_models.dart';
import '../services/sensor_service.dart';
import '../widgets/lesson_scaffold.dart';

/// Lesson 5 — accelerometer and gyroscope on one screen, streamed to Dart.
///
/// This is the "hello world" of sensors: nothing is interpreted, the values are
/// printed as the hardware reports them, and start/stop maps one-to-one onto
/// EventChannel `onListen` / `onCancel`.
class Lesson05SensorMonitor extends StatefulWidget {
  const Lesson05SensorMonitor({super.key});

  @override
  State<Lesson05SensorMonitor> createState() => _Lesson05SensorMonitorState();
}

class _Lesson05SensorMonitorState extends State<Lesson05SensorMonitor> {
  final SensorService _service = SensorService();

  StreamSubscription<VectorReading>? _accelSub;
  StreamSubscription<VectorReading>? _gyroSub;

  VectorReading? _accel;
  VectorReading? _gyro;
  Map<String, bool> _available = const <String, bool>{};
  String? _error;

  /// Last 120 accelerometer magnitudes (~2 s at SENSOR_DELAY_GAME).
  final List<double> _trace = <double>[];

  bool _running = false;
  int _events = 0;
  int _windowEvents = 0;
  DateTime _windowStart = DateTime.now();
  double _eventsPerSecond = 0;

  @override
  void initState() {
    super.initState();
    _loadAvailability();
  }

  Future<void> _loadAvailability() async {
    try {
      final Map<String, bool> available = await _service.availability();
      if (!mounted) return;
      setState(() => _available = available);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = 'availability(): $error');
    }
  }

  void _start() {
    // Cancel first: a second listen() on the same EventChannel is rejected
    // natively (ALREADY_LISTENING), so the screen never leaks a subscription.
    _accelSub?.cancel();
    _gyroSub?.cancel();
    setState(() {
      _error = null;
      _running = true;
      _trace.clear();
      _events = 0;
      _windowEvents = 0;
      _windowStart = DateTime.now();
      _eventsPerSecond = 0;
    });
    _accelSub = _service.accelerometer().listen(
      _onAccelerometer,
      onError: _onStreamError,
    );
    _gyroSub = _service.gyroscope().listen((VectorReading reading) {
      setState(() => _gyro = reading);
    }, onError: _onStreamError);
  }

  void _onAccelerometer(VectorReading reading) {
    final DateTime now = DateTime.now();
    final int windowMs = now.difference(_windowStart).inMilliseconds;
    double rate = _eventsPerSecond;
    if (windowMs >= 500) {
      // Measured rate, not the requested one: hardware and the channel both cap it.
      rate = _windowEvents * 1000 / windowMs;
    }
    setState(() {
      _accel = reading;
      _events++;
      if (windowMs >= 500) {
        _windowEvents = 0;
        _windowStart = now;
        _eventsPerSecond = rate;
      } else {
        _windowEvents++;
      }
      _trace.add(reading.magnitude);
      if (_trace.length > 120) _trace.removeAt(0);
    });
  }

  void _onStreamError(Object error) {
    if (!mounted) return;
    // PlatformException(code: NO_SENSOR) arrives here, as a *stream* error rather
    // than a thrown Future, because EventChannel reports errors through the sink.
    setState(() {
      _running = false;
      _error = '$error';
    });
    _stopListening();
  }

  Future<void> _stopListening() async {
    await _accelSub?.cancel();
    await _gyroSub?.cancel();
    _accelSub = null;
    _gyroSub = null;
  }

  Future<void> _stop() async {
    await _stopListening();
    if (!mounted) return;
    setState(() => _running = false);
  }

  @override
  void dispose() {
    _accelSub?.cancel();
    _gyroSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return LessonScaffold(
      title: '5 · Live sensor monitor',
      summary:
          'Two EventChannels, one per sensor. Start registers a native listener, '
          'stop unregisters it, and every value in between is pushed to Dart.',
      channelName:
          '${SensorService.channelName}  ·  '
          '${SensorService.accelerometerChannelName}  ·  '
          '${SensorService.gyroscopeChannelName}',
      content: <Widget>[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (final MapEntry<String, bool> entry in _available.entries)
              Chip(
                avatar: Icon(
                  entry.value ? Icons.check_circle : Icons.block,
                  size: 18,
                  color: entry.value
                      ? theme.colorScheme.primary
                      : theme.colorScheme.error,
                ),
                label: Text(entry.key),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: <Widget>[
            FilledButton.icon(
              onPressed: _running ? _stop : _start,
              icon: Icon(_running ? Icons.stop : Icons.play_arrow),
              label: Text(_running ? 'Stop listening' : 'Start listening'),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: () => setState(_trace.clear),
              child: const Text('Clear trace'),
            ),
          ],
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: 8),
          Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
        ],
        const SizedBox(height: 12),
        _VectorCard(
          title: 'Accelerometer (m/s²)',
          reading: _accel,
          suffix: 'm/s²',
        ),
        const SizedBox(height: 8),
        _VectorCard(
          title: 'Gyroscope (rad/s)',
          reading: _gyro,
          suffix: 'rad/s',
        ),
        const SizedBox(height: 8),
        Text(
          '|a| ${(_accel?.magnitude ?? 0).toStringAsFixed(2)} m/s²  ·  '
          'events $_events  ·  ${_eventsPerSecond.toStringAsFixed(0)}/s  ·  '
          'accuracy ${sensorAccuracyLabel(_accel?.accuracy ?? SensorAccuracy.unknown)}',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 72,
          width: double.infinity,
          child: CustomPaint(
            painter: _TracePainter(
              values: List<double>.of(_trace),
              color: theme.colorScheme.primary,
              gridColor: theme.colorScheme.outline,
            ),
          ),
        ),
        Text(
          'Accelerometer magnitude, last 120 events. Flat on a table it sits at 9.81.',
          style: theme.textTheme.bodySmall,
        ),
      ],
      howItWorks: const <String>[
        'Dart: listen() on an EventChannel sends a "listen" envelope; the engine calls the native StreamHandler.onListen.',
        'Kotlin: onListen resolves the sensor with getDefaultSensor(type) and registers a SensorEventListener on the main looper.',
        'Kotlin: every onSensorChanged packs x/y/z, accuracy and the hardware timestamp into a Map and calls sink.success(map).',
        'Dart: the Map arrives as Map<Object?, Object?> — StandardMessageCodec has no typed maps, so the model casts the fields.',
        'Dart: cancel() triggers onCancel, which unregisters the listener. Without that the sensor keeps running and draining battery.',
      ],
      commonMistakes: const <String>[
        'Polling a MethodChannel in a Timer instead of using EventChannel: you get stale values, missed events and wasted wake-ups.',
        'Forgetting to cancel in dispose(): leaving the screen keeps the sensor hot until the app dies.',
        'Calling listen() twice on the same stream without cancelling: the Kotlin handler answers ALREADY_LISTENING, which arrives as a stream error, not a thrown exception.',
        'Expecting the requested sample rate: SENSOR_DELAY_GAME is a hint. The screen prints the measured rate for exactly this reason.',
        'Reading the accelerometer as "movement": at rest it reads ~9.81 on one axis, because gravity is part of the measurement.',
      ],
      tryItYourself: const <String>[
        'Log the payload keys on the first event and delete one of them in Kotlin: the Dart model then falls back to 0 and the bug is silent — add a check instead.',
        'Add a third stream for the magnetometer and watch the chips: on an emulator it is usually missing, so the NO_SENSOR path is the lesson.',
        'Change SENSOR_DELAY_GAME to SENSOR_DELAY_FASTEST in VectorSensorStream and compare the printed rate with the battery drain in Settings → Battery.',
      ],
    );
  }
}

class _VectorCard extends StatelessWidget {
  const _VectorCard({
    required this.title,
    required this.reading,
    required this.suffix,
  });

  final String title;
  final VectorReading? reading;
  final String suffix;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final VectorReading? value = reading;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text(title, style: theme.textTheme.labelLarge),
                Text(
                  value == null ? 'waiting…' : value.accuracy.name,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              value == null
                  ? 'x —   y —   z —'
                  : 'x ${value.x.toStringAsFixed(2)}   '
                        'y ${value.y.toStringAsFixed(2)}   '
                        'z ${value.z.toStringAsFixed(2)}  $suffix',
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

class _TracePainter extends CustomPainter {
  const _TracePainter({
    required this.values,
    required this.color,
    required this.gridColor,
  });

  final List<double> values;
  final Color color;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint grid = Paint()
      ..color = gridColor.withValues(alpha: 0.25)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(0, size.height - size.height * (9.81 / 25)),
      Offset(size.width, size.height - size.height * (9.81 / 25)),
      grid,
    );
    if (values.length < 2) return;

    // Fixed 0..25 m/s² scale: scaling to the current maximum would make a still
    // phone look as noisy as a shaken one.
    final Path path = Path();
    for (int i = 0; i < values.length; i++) {
      final double x = size.width * i / (values.length - 1);
      final double y =
          size.height - (values[i] / 25).clamp(0.0, 1.0) * size.height;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant _TracePainter oldDelegate) =>
      oldDelegate.values.length != values.length ||
      oldDelegate.color != color;
}
