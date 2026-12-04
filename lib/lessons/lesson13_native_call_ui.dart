import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/call_models.dart';
import '../services/call_platform_service.dart';
import '../widgets/lesson_scaffold.dart';
import '../widgets/output_card.dart';

/// Lesson 13: open a native, full-screen Activity over the lock screen.
///
/// No service and no notification yet — this lesson is only about proving that
/// a Kotlin screen can appear on top of a locked phone while Flutter is asleep.
class Lesson13NativeCallUi extends StatefulWidget {
  const Lesson13NativeCallUi({super.key});

  @override
  State<Lesson13NativeCallUi> createState() => _Lesson13NativeCallUiState();
}

class _Lesson13NativeCallUiState extends State<Lesson13NativeCallUi> {
  final CallPlatformService _service = CallPlatformService();
  final TextEditingController _name = TextEditingController(text: 'Aarav Sharma');
  final TextEditingController _handle = TextEditingController(text: '+91 98765 43210');

  final List<String> _log = <String>[];
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _handle.dispose();
    super.dispose();
  }

  void _append(String line) {
    setState(() {
      _log.insert(0, line);
      if (_log.length > 8) {
        _log.removeLast();
      }
    });
  }

  Future<void> _show() async {
    if (!CallPlatformService.isSupported) {
      _append('Android only: iOS has no equivalent for a custom incoming-call screen.');
      return;
    }
    setState(() => _busy = true);
    try {
      final bool opened = await _service.showCallScreen(
        CallRequest(callerName: _name.text, callerHandle: _handle.text),
      );
      _append('showCallScreen → $opened · native Activity launched');
    } on PlatformException catch (error) {
      _append('PlatformException ${error.code}: ${error.message}');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return LessonScaffold(
      title: '13 · Native call screen',
      summary:
          'A call screen cannot be a Flutter widget: it has to be an Android Activity that the system '
          'shows over the keyguard, even when no Flutter engine is running. This lesson opens that Activity.',
      channelName: CallPlatformService.channelName,
      content: <Widget>[
        TextField(
          controller: _name,
          decoration: const InputDecoration(
            labelText: 'Caller name',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _handle,
          decoration: const InputDecoration(
            labelText: 'Caller handle',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _busy ? null : _show,
          icon: const Icon(Icons.phone_in_talk),
          label: const Text('Show the native call screen'),
        ),
        const SizedBox(height: 6),
        const Text(
          'Lock the device first: the same screen is the point of lesson 14, '
          'where it is opened by a notification instead of a button.',
        ),
        const SizedBox(height: 12),
        OutputCard(title: 'Log', lines: _log),
      ],
      howItWorks: const <String>[
        'The Flutter side only sends a CallRequest over a MethodChannel. The screen itself is CallActivity.kt, a plain Android Activity with a dark theme and two ImageButtons.',
        'showCallScreen starts the Activity with EXTRA_MANAGED_BY_SERVICE = false, so this lesson has no ringtone and no service: Accept just swaps the layout so you can see the states.',
        'Three window flags do the real work: setShowWhenLocked(true) draws above the keyguard, setTurnScreenOn(true) wakes the screen, and requestDismissKeyguard removes the swipe-to-unlock step.',
        'launchMode="singleInstance" + "showOnLockScreen=true" in the manifest are what let the system start this Activity on a locked device at all.',
        'The Activity renders a CallSession (plain data), never a call object held in memory. That is what makes lesson 16 (process death) possible.',
      ],
      commonMistakes: const <String>[
        'Trying to build the incoming-call UI in Flutter: the engine needs 1-2 s to start and only exists inside its own Activity, so the phone rings to a blank screen.',
        'Forgetting setTurnScreenOn: the Activity opens, the screen stays dark, and it looks like nothing happened.',
        'Using an Activity theme with an action bar, or a light theme with dark text: the screen appears but looks like a settings page.',
        'Starting the Activity from a background service with startActivity: blocked by Android 10+ background-activity restrictions. The notification full-screen intent is the supported path.',
      ],
      tryItYourself: const <String>[
        'Remove setShowWhenLocked(true) and lock the device: the Activity is created but stays behind the keyguard. That single line is the difference.',
        'Add a second caller and open both screens: singleInstance reuses the same instance, so the second call replaces the first instead of stacking.',
      ],
    );
  }
}
