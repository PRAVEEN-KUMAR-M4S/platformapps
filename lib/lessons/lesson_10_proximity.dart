import 'dart:async';

import 'package:flutter/material.dart';

import '../models/sensor_models.dart';
import '../services/sensor_service.dart';
import '../widgets/lesson_scaffold.dart';

/// Lesson 10 — an on-change sensor, and the classic reason it exists:
/// turning the screen off while the phone is held to your ear.
class Lesson10Proximity extends StatefulWidget {
  const Lesson10Proximity({super.key});

  @override
  State<Lesson10Proximity> createState() => _Lesson10ProximityState();
}

class _Lesson10ProximityState extends State<Lesson10Proximity> {
  final SensorService _service = SensorService();

  StreamSubscription<ProximityReading>? _sub;
  ProximityReading? _reading;
  bool _running = false;
  bool _available = true;
  String? _error;

  /// Set when the user taps the simulated screen-off overlay; cleared as soon as
  /// the object moves away, exactly like a real "wake on far" rule.
  bool _forcedAwake = false;

  /// Newest first, capped so the list stays readable.
  final List<String> _log = <String>[];

  bool get _screenOff => (_reading?.isNear ?? false) && !_forcedAwake;

  void _start() {
    setState(() {
      _running = true;
      _error = null;
      _log.clear();
    });
    _sub = _service.proximity().listen((ProximityReading reading) {
      final String state = reading.isNear ? 'NEAR' : 'FAR';
      setState(() {
        _reading = reading;
        if (!reading.isNear) _forcedAwake = false;
        _log.insert(
          0,
          '${TimeOfDay.now().format(context)}  $state  '
              'value ${reading.value.toStringAsFixed(1)} / '
              'max ${reading.maxRange.toStringAsFixed(1)}',
        );
        if (_log.length > 6) _log.removeLast();
      });
    }, onError: (Object error) {
      if (!mounted) return;
      setState(() {
        _running = false;
        _available = false;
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
    final ThemeData theme = Theme.of(context);
    final ProximityReading? reading = _reading;
    return LessonScaffold(
      title: '10 · Proximity sensor',
      summary:
          'Proximity reports near/far, not a distance. The classic use is '
          'switching the screen off during a call — simulated here with an overlay.',
      channelName: SensorService.proximityChannelName,
      content: <Widget>[
        Stack(
          children: <Widget>[
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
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
                        _available ? Icons.sensors : Icons.block,
                        size: 18,
                      ),
                      label: Text(
                        _available ? 'on-change sensor' : 'no sensor',
                      ),
                    ),
                  ],
                ),
                if (_error != null) ...<Widget>[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ],
                const SizedBox(height: 12),
                Card(
                  margin: EdgeInsets.zero,
                  color: reading == null
                      ? theme.colorScheme.surfaceContainerHighest
                      : (reading.isNear
                            ? theme.colorScheme.errorContainer
                            : theme.colorScheme.primaryContainer),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          reading == null
                              ? 'waiting for the first event…'
                              : (reading.isNear ? 'NEAR' : 'FAR'),
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          reading == null
                              ? 'value — / max —'
                              : 'value ${reading.value.toStringAsFixed(1)}  ·  '
                                    'max range ${reading.maxRange.toStringAsFixed(1)}  ·  '
                                    'screen ${_screenOff ? 'off' : 'on'}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text('Event log', style: theme.textTheme.labelLarge),
                const SizedBox(height: 4),
                if (_log.isEmpty)
                  Text('no events yet', style: theme.textTheme.bodySmall)
                else
                  for (final String line in _log)
                    Text(
                      line,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontFamily: 'monospace',
                      ),
                    ),
                const SizedBox(height: 8),
                Text(
                  'Cover the top of the phone (next to the earpiece) with your '
                  'hand. Only changes arrive — there is no 50 Hz stream to read.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
            if (_screenOff)
              Positioned.fill(
                child: GestureDetector(
                  onTap: () => setState(() => _forcedAwake = true),
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.black,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.all(24),
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: const <Widget>[
                        Icon(
                          Icons.screen_lock_portrait,
                          color: Colors.white54,
                          size: 48,
                        ),
                        SizedBox(height: 12),
                        Text(
                          'Screen off (simulated)',
                          style: TextStyle(color: Colors.white70, fontSize: 18),
                        ),
                        SizedBox(height: 8),
                        Text(
                          'An object is within the proximity range.\n'
                          'Tap to wake — it turns off again while the object stays.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white38, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
      howItWorks: const <String>[
        'Proximity sensors are binary in practice: they report the near distance (often 0) and the far distance (often the maximum range).',
        'isNear is derived as value < maximumRange — a convention, not an API guarantee, which is why the raw values are printed too.',
        'It is an on-change sensor: the platform delivers an event when the state changes, not 50 times per second. A gap in the log means nothing happened.',
        'The overlay is the honest simulation of what a real app does: it does not switch the display off, it stops drawing and disables touch.',
        'The wake rule ("far clears the manual wake flag") is the same pattern as the phone app: wake when the object leaves, not on a timer.',
      ],
      commonMistakes: const <String>[
        'Showing the value as centimetres: on most devices it is 0 or 5.0, and "0 cm" is not a measurement.',
        'Assuming the sensor exists: many tablets and emulators have none, and getDefaultSensor returns null.',
        'Registering at SENSOR_DELAY_GAME for an on-change sensor: it adds nothing; the hardware decides when to report.',
        'Leaving the stream subscribed while the screen is off — that is precisely how a call app drains a battery.',
        'Turning the real display off with window flags: without a foreground service the system fights you; the overlay is the lesson, the OS is the product.',
      ],
      tryItYourself: const <String>[
        'Move your hand slowly towards the sensor and watch the log: the transition happens at one distance, with no intermediate values.',
        'Add a second overlay state: if the object stays near for more than 5 seconds, show "held to ear" — a timer plus the sensor.',
        'Run it on an emulator, see NO_SENSOR, then make the screen show "not available" instead of an error toast — that is real-device parity.',
      ],
    );
  }
}
