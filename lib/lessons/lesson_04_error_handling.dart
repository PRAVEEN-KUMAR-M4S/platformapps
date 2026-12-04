import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/lesson04_error_service.dart';
import '../widgets/lesson_scaffold.dart';
import '../widgets/output_card.dart';

/// Lesson 4 screen: trigger every failure mode and read the exact exception
/// Dart sees for each one.
class Lesson04ErrorHandling extends StatefulWidget {
  const Lesson04ErrorHandling({super.key});

  @override
  State<Lesson04ErrorHandling> createState() => _Lesson04ErrorHandlingState();
}

class _Lesson04ErrorHandlingState extends State<Lesson04ErrorHandling> {
  final ErrorDemoService _service = ErrorDemoService();

  bool _busy = false;
  final List<String> _log = <String>[];

  void _append(String line) {
    // Keep the log short so the screen stays readable; newest at the top.
    setState(() {
      _log.insert(0, line);
      if (_log.length > 8) {
        _log.removeLast();
      }
    });
  }

  Future<void> _run(String label, Future<String> Function() call) async {
    setState(() => _busy = true);
    try {
      final String value = await call();
      if (!mounted) return;
      _append('$label → success("$value")');
    } on MissingPluginException catch (error) {
      // No handler at all. Not a PlatformException: nothing native ever replied.
      if (!mounted) return;
      _append('$label → MissingPluginException: ${error.message ?? 'no handler'}');
    } on PlatformException catch (error) {
      // A handler did answer, with result.error(...) or FlutterError.
      if (!mounted) return;
      _append('$label → PlatformException(code: ${error.code})');
      _append('    message: ${error.message ?? 'null'}');
      _append('    details: ${error.details ?? 'null'}');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<(String, Future<String> Function())> scenarios =
        <(String, Future<String> Function())>[
      ('result.success', _service.succeed),
      (
        'result.error (÷ by 0)',
        () => _service.divide(a: 10, b: 0).then((double v) => v.toString()),
      ),
      ('result.notImplemented', _service.callNotImplemented),
      ('unregistered channel', _service.callMissingPlugin),
      ('delayed result', _service.slowSuccess),
    ];

    return LessonScaffold(
      title: '4 · Error handling',
      summary:
          'A native call has three failure shapes: result.error (structured PlatformException), '
          'result.notImplemented (surfaces as MissingPluginException), and no handler at all (also MissingPluginException).',
      channelName: ErrorDemoService.channelName,
      content: <Widget>[
        for (final (String label, Future<String> Function() call) in scenarios)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OutlinedButton(
              onPressed: _busy ? null : () => _run(label, call),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(label),
              ),
            ),
          ),
        const SizedBox(height: 4),
        OutputCard(
          title: 'Exception log (newest first)',
          lines: _log,
          isError: _log.isNotEmpty,
        ),
      ],
      howItWorks: const <String>[
        'result.success(value): reply is a success envelope, Dart completes the Future with the decoded value.',
        'result.error(code, message, details): reply is an error envelope, Dart throws PlatformException with those three fields (details must be codec-serialisable).',
        'result.notImplemented(): Android sends an *empty* reply; the Dart side interprets that as MissingPluginException. On iOS you call result(FlutterMethodNotImplemented).',
        'No MethodChannel registered for the name: the engine replies with an empty message immediately, so Dart throws MissingPluginException without any native code running.',
        'Answering later is allowed: keep the result object and call it once, from the UI thread, whenever the work finishes.',
      ],
      commonMistakes: const <String>[
        'Catching only PlatformException: MissingPluginException is a different type and will escape to the zone/FlutterError handler.',
        'Putting non-codec values in `details` (a Build object, a Date, an enum) — the error itself then fails to encode and you get a confusing crash.',
        'Calling result.error and then result.success in a try/catch: "Reply already submitted" IllegalStateException.',
        'Swallowing the failure in Dart with catch (_) {} so the caller cannot tell success from failure.',
        'Assuming notImplemented gives a PlatformException and writing code like `on PlatformException catch` to detect a missing method — it will not catch it.',
      ],
      tryItYourself: const <String>[
        'Add a native method that throws an uncaught exception on the UI thread (try/catch it around the whole handler and answer with result.error of type "UNCAUGHT"). Notice that an uncaught one crashes the app instead.',
        'Change ErrorDemoService to expose a sealed result type (Success / Failure) so the screens never see PlatformException.',
      ],
    );
  }
}
