import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/lesson02_math_service.dart';
import '../widgets/lesson_scaffold.dart';
import '../widgets/output_card.dart';

/// Lesson 2 screen: send two numbers, get a Map back, and print which native
/// type each value became.
class Lesson02Arguments extends StatefulWidget {
  const Lesson02Arguments({super.key});

  @override
  State<Lesson02Arguments> createState() => _Lesson02ArgumentsState();
}

class _Lesson02ArgumentsState extends State<Lesson02Arguments> {
  final MathService _service = MathService();
  final TextEditingController _aController = TextEditingController(text: '5');
  final TextEditingController _bController = TextEditingController(text: '3');

  bool _busy = false;
  bool _failed = false;
  List<String> _lines = const <String>['No call yet — press Compute.'];

  @override
  void dispose() {
    _aController.dispose();
    _bController.dispose();
    super.dispose();
  }

  /// A trailing ".0" makes it a double; otherwise int. Declaring the parameter
  /// as `num` in the service is what preserves this distinction on the wire.
  num _parse(String raw) {
    return raw.contains('.') ? double.parse(raw) : int.parse(raw);
  }

  Future<void> _compute() async {
    late final num a;
    late final num b;
    try {
      a = _parse(_aController.text.trim());
      b = _parse(_bController.text.trim());
    } on FormatException {
      setState(() {
        _failed = true;
        _lines = const <String>['Those are not numbers. Use 5, 5.5 or -2.'];
      });
      return;
    }

    setState(() {
      _busy = true;
      _failed = false;
      _lines = <String>[
        'Dart sends {"a": $a, "b": $b}',
        'Dart runtime types: ${a.runtimeType}, ${b.runtimeType}',
      ];
    });

    try {
      final MathReply reply = await _service.compute(a: a, b: b);
      if (!mounted) return;
      setState(() {
        _lines = <String>[
          'Dart sent: a=${a.runtimeType}, b=${b.runtimeType}',
          'Native saw: a=${reply.nativeTypes['a']}, b=${reply.nativeTypes['b']}',
          'sum        -> ${reply.sum}',
          'difference -> ${reply.difference}',
          'product    -> ${reply.product}',
          'quotient   -> ${reply.quotient?.toString() ?? 'null (native sent null)'}',
          'average     -> ${reply.average}',
        ];
      });
    } on MissingPluginException {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _lines = const <String>[
          'MissingPluginException — channel name or native registration is wrong.',
        ];
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _lines = <String>[
          'PlatformException(code: ${error.code})',
          'message: ${error.message}',
          'details: ${error.details}',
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
      title: '2 · MethodChannel with arguments',
      summary:
          'Send a Map, compute natively, return a Map. The interesting part is the type mapping: '
          'Dart int/double, Kotlin java.lang.Integer/Double, Swift NSNumber.',
      channelName: MathService.channelName,
      content: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: TextField(
                controller: _aController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'a',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _bController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'b',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          'Tip: try 5 and 3, then 5.0 and 3 to watch the native type change.',
          style: TextStyle(fontSize: 12),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _busy ? null : _compute,
          icon: const Icon(Icons.calculate),
          label: Text(_busy ? 'Calling…' : 'Compute natively'),
        ),
        const SizedBox(height: 12),
        OutputCard(title: 'Dart side', lines: _lines, isError: _failed),
      ],
      howItWorks: const <String>[
        'Dart: invokeMapMethod("compute", {"a": …, "b": …}). StandardMessageCodec writes a map keyed by String with dynamic values.',
        'Kotlin: call.arguments arrives as Map<*, *>; read values as Number because Dart int is Integer/Long and Dart double is Double.',
        'Swift: call.arguments arrives as [String: Any] containing NSNumber values; NSNumber.doubleValue does the conversion.',
        'Native: builds a HashMap / [String: Any] and answers once. The same codec walks it back into a Dart Map<String, dynamic>.',
      ],
      commonMistakes: const <String>[
        'Reading args with `as? Int`: works for 5, fails for 5.0 (it is a Double), so b suddenly "disappears".',
        'Dart sending a Map<Object, Object> with non-String keys — StandardMessageCodec allows it, but Kotlin Map<*, *> lookups then silently miss.',
        'Forgetting that keys are case-sensitive and that a missing key is null, not an error.',
        'Returning a platform object (e.g. a Build object) directly: only codec types (null, bool, int, double, String, List, Map, typed data) survive. Convert to a map of primitives first.',
        'Assuming ints stay ints: 5.0 / 2.0 is a Double on the way back, so invokeMethod<int> throws even though "the numbers are whole".',
      ],
      tryItYourself: const <String>[
        'Add "average" to the returned map and render it as a third line.',
        'Send a nested map, e.g. {"a": 5, "b": 3, "meta": {"mode": "mod"}}, and return `a % b` only when meta.mode == "mod".',
        'Send a very large int (e.g. 9007199254740993) and watch the Kotlin type become java.lang.Long while Dart stays int.',
      ],
    );
  }
}
