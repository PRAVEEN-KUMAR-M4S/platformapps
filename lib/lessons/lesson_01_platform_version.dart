import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/lesson01_platform_version_service.dart';
import '../widgets/lesson_scaffold.dart';
import '../widgets/output_card.dart';

/// Lesson 1 screen: one button, one named method, one String back.
class Lesson01PlatformVersion extends StatefulWidget {
  const Lesson01PlatformVersion({super.key});

  @override
  State<Lesson01PlatformVersion> createState() =>
      _Lesson01PlatformVersionState();
}

class _Lesson01PlatformVersionState extends State<Lesson01PlatformVersion> {
  final PlatformVersionService _service = PlatformVersionService();

  bool _busy = false;
  bool _failed = false;
  List<String> _lines = const <String>['No call yet — press the button.'];

  Future<void> _callbuild() async {
    setState(() {
      _busy = true;
      _failed = false;
      _lines = const <String>['invokeMethod("getPlatformVersion") sent…'];
    });
    try {
      final String version = await _service.getPlatformBuildId();
      if (!mounted) return;
      setState(() {
        _lines = <String>[
          'Native reply: "$version"',
          'Decoded on Dart as String.',
        ];
      });
    } on MissingPluginException {
      // Thrown for an unknown channel name, an unregistered method, or running
      // on a platform with no native implementation (web/desktop/windows here).
      if (!mounted) return;
      setState(() {
        _failed = true;
        _lines = const <String>[
          'MissingPluginException: nothing answered on this channel.',
          'Check the channel name, and remember hot reload cannot add native code.',
        ];
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _lines = <String>[
          'PlatformException(code: ${error.code})',
          error.message ?? '(no message)',
        ];
      });
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _call() async {
    setState(() {
      _busy = true;
      _failed = false;
      _lines = const <String>['invokeMethod("getPlatformVersion") sent…'];
    });

    try {
      final String version = await _service.getPlatformVersion();
      if (!mounted) return;
      setState(() {
        _lines = <String>[
          'Native reply: "$version"',
          'Decoded on Dart as String.',
        ];
      });
    } on MissingPluginException {
      // Thrown for an unknown channel name, an unregistered method, or running
      // on a platform with no native implementation (web/desktop/windows here).
      if (!mounted) return;
      setState(() {
        _failed = true;
        _lines = const <String>[
          'MissingPluginException: nothing answered on this channel.',
          'Check the channel name, and remember hot reload cannot add native code.',
        ];
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _lines = <String>[
          'PlatformException(code: ${error.code})',
          error.message ?? '(no message)',
        ];
      });
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return LessonScaffold(
      title: '1 · MethodChannel basics',
      summary:
          'Dart asks Kotlin/Swift for one string. This is the whole round trip: '
          'invoke a named method, native runs one function, native answers once on `result`.',
      channelName: PlatformVersionService.channelName,
      content: <Widget>[
        FilledButton.icon(
          onPressed: _busy ? null : _call,
          icon: const Icon(Icons.play_arrow),
          label: Text(_busy ? 'Calling…' : 'Call getPlatformVersion()'),
        ),
        const SizedBox(height: 12),
        OutputCard(title: 'Dart side', lines: _lines, isError: _failed),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _busy ? null : _callbuild,
          icon: const Icon(Icons.play_arrow),
          label: Text(_busy ? 'Calling…' : 'Call getBuildId()'),
        ),
        const SizedBox(height: 12),
        OutputCard(title: 'Dart side', lines: _lines, isError: _failed),
      ],
      howItWorks: const <String>[
        'Dart: invokeMethod("getPlatformVersion") serialises the call with StandardMessageCodec and hands bytes to the engine.',
        'Engine: routes the bytes to the MethodChannel registered under that exact name in MainActivity.kt / AppDelegate.swift.',
        'Native: the handler runs on the platform UI thread, switches on call.method, and answers with result.success("...").',
        'Dart: the pending Future completes with the decoded value — a Kotlin String or Swift String becomes a Dart String.',
      ],
      commonMistakes: const <String>[
        'Channel name typo ("lesson_1" vs "lesson_01"): Dart throws MissingPluginException and the native handler never fires.',
        'Forgetting result.success: the Future never completes, so the button looks stuck with no error.',
        'Answering twice (success then error): native throws "Reply already submitted".',
        'Editing Kotlin/Swift and pressing r: native code is compiled, so you need a full stop and `flutter run` again.',
        'Calling the channel before runApp/engine is ready — the handler is registered in configureFlutterEngine, so it is fine here, but a plugin constructed in main() before runApp is not.',
      ],
      tryItYourself: const <String>[
        'Add a second method "getBuildId" returning a String, wire a second button, and return Build.ID on Android vs a fixed string on iOS.',
        'Make native return an Int while Dart still calls invokeMethod<String>: read the TypeError, then change the generic to invokeMethod<int>.',
      ],
    );
  }
}
