import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/sensor_models.dart';
import '../services/sensor_service.dart';
import '../widgets/lesson_scaffold.dart';

/// Lesson 11 — lux in, theme out. The only sensor lesson where the reading
/// changes something other than a number on screen.
class Lesson11LightMeter extends StatefulWidget {
  const Lesson11LightMeter({super.key});

  @override
  State<Lesson11LightMeter> createState() => _Lesson11LightMeterState();
}

class _Lesson11LightMeterState extends State<Lesson11LightMeter> {
  final SensorService _service = SensorService();

  StreamSubscription<ScalarReading>? _sub;
  ScalarReading? _reading;
  bool _running = false;
  bool _autoTheme = true;
  String? _error;

  static const double _darkThreshold = 40;

  double get _lux => _reading?.value ?? 0;

  /// log scale: 1 lux and 10 000 lux in the same gauge would otherwise leave
  /// every indoor reading pinned to zero.
  double get _fraction =>
      (math.log(_lux + 1) / math.log(20001)).clamp(0.0, 1.0);

  bool get _wantsDark => _autoTheme && _lux < _darkThreshold;

  String get _label {
    if (_reading == null) return 'no reading';
    if (_lux < 10) return 'very dark';
    if (_lux < _darkThreshold) return 'dim — theme switches here';
    if (_lux < 200) return 'indoor';
    if (_lux < 1000) return 'bright indoor';
    return 'daylight';
  }

  void _start() {
    setState(() {
      _running = true;
      _error = null;
    });
    _sub = _service.light().listen((ScalarReading reading) {
      setState(() => _reading = reading);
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

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData base = Theme.of(context);
    // A local theme swap: changing the whole app's theme from a sensor would be
    // hostile in a lab, so the lesson owns only its own screen.
    final ThemeData effective = _wantsDark
        ? ThemeData(
            useMaterial3: true,
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF0B6E4F),
              brightness: Brightness.dark,
            ),
          )
        : base;

    return Theme(
      data: effective,
      child: Builder(
        builder: (BuildContext context) {
          final ThemeData theme = Theme.of(context);
          return LessonScaffold(
            title: '11 · Ambient light meter',
            summary:
                'Lux is one number, but it spans eight orders of magnitude — '
                'which is why the gauge is logarithmic and the thresholds are ranges.',
            channelName: SensorService.lightChannelName,
            content: <Widget>[
              Row(
                children: <Widget>[
                  FilledButton.icon(
                    onPressed: _running ? _stop : _start,
                    icon: Icon(_running ? Icons.stop : Icons.play_arrow),
                    label: Text(_running ? 'Stop' : 'Start'),
                  ),
                  const SizedBox(width: 12),
                  Chip(
                    avatar: Icon(
                      _reading?.accuracy == SensorAccuracy.high
                          ? Icons.verified
                          : Icons.help_outline,
                      size: 18,
                    ),
                    label: Text(
                      'accuracy '
                      '${sensorAccuracyLabel(_reading?.accuracy ?? SensorAccuracy.unknown)}',
                    ),
                  ),
                ],
              ),
              if (_error != null) ...<Widget>[
                const SizedBox(height: 8),
                Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
              ],
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Text(
                    _reading == null ? '—' : _lux.toStringAsFixed(_lux < 10 ? 1 : 0),
                    style: theme.textTheme.displayMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      fontFamily: 'monospace',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text('lux', style: theme.textTheme.titleMedium),
                  ),
                ],
              ),
              Text(_label, style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(value: _fraction, minHeight: 12),
              ),
              const SizedBox(height: 4),
              Text(
                '0 lx ——— 40 (theme switch) ——— 1 000 ——— 20 000 lx',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _autoTheme,
                onChanged: (bool value) => setState(() => _autoTheme = value),
                title: const Text('Theme follows the light'),
                subtitle: Text(
                  _autoTheme
                      ? (_wantsDark
                            ? 'dark theme: below ${_darkThreshold.toStringAsFixed(0)} lux'
                            : 'light theme: at or above ${_darkThreshold.toStringAsFixed(0)} lux')
                      : 'manual: the screen keeps its own theme',
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Cover the sensor with your hand, then point the phone at a lamp. '
                'Indoor light is 50–500 lux; direct sun is over 10 000.',
                style: theme.textTheme.bodySmall,
              ),
            ],
            howItWorks: const <String>[
              'TYPE_LIGHT reports lux on one axis — the same SlateScalarStream shape as any single-value sensor.',
              'Lux is not linear in perception: 10 lux is a dark room and 1 000 is an office, so the gauge maps log(lux) instead of lux.',
              'The threshold (40 lux) is a product decision, not a platform one: below it the screen switches to a dark theme, above it back.',
              'The Theme widget is rebuilt around this screen only, so the rest of the lab is untouched — scope is part of the design.',
              'Accuracy here is coarse: some devices report HIGH forever, others never update it after the first event.',
            ],
            commonMistakes: const <String>[
              'Switching the theme on every reading near the threshold: add hysteresis, or the screen strobes in a dim room.',
              'A linear gauge: every indoor value ends up in the first pixel.',
              'Assuming a light sensor exists: many tablets have none, and the channel reports NO_SENSOR.',
              'Changing Theme.of(context) globally from a stream: it rebuilds the whole app and fights the user’s own choice.',
              'Treating lux as exact: a phone’s light sensor is behind glass and is easily shadowed by a finger.',
            ],
            tryItYourself: const <String>[
              'Add 10 lux of hysteresis (dark below 40, light above 50) and watch the strobing stop.',
              'Log two minutes of readings to a list and show the average: that is how auto-brightness actually decides.',
              'Move the threshold to 200 lux and use the app in a dim room — the theme is now wrong, which is why this is a setting and not a constant.',
            ],
          );
        },
      ),
    );
  }
}
