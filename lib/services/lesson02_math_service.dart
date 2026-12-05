import 'package:flutter/services.dart';

/// Typed wrapper around the reply from `compute`.
class MathReply {
  const MathReply({
    required this.sum,
    required this.difference,
    required this.product,
    required this.quotient,
    required this.nativeTypes,
    required this.average,
  });

  /// All arithmetic results are doubles because the native side widens the
  /// incoming numbers to Double before computing.
  final double sum;
  final double difference;
  final double product;

  /// Null when the native side sent null (division by zero) rather than an error.
  final double? quotient;
  final double average;

  /// The *native* runtime type of each argument, e.g. `java.lang.Integer` /
  /// `__NSCFNumber`. This is the actual type-mapping lesson.
  final Map<String, String> nativeTypes;

  /// Parses defensively: the codec gives back `num` for numbers, and a
  /// missing/renamed key would throw here instead of deep inside the UI.
  factory MathReply.fromMap(Map<String, dynamic> map) {
    double read(String key) => (map[key] as num).toDouble();
    final Map<dynamic, dynamic> rawTypes =
        (map['nativeTypes'] as Map<dynamic, dynamic>?) ??
        const <dynamic, dynamic>{};

    return MathReply(
      sum: read('sum'),
      difference: read('difference'),
      product: read('product'),
      quotient: (map['quotient'] as num?)?.toDouble(),
      average: (map['average']),
      nativeTypes: rawTypes.map<String, String>(
        (dynamic key, dynamic value) =>
            MapEntry<String, String>(key.toString(), value.toString()),
      ),
    );
  }
}

/// Lesson 2 — MethodChannel with a Map argument and a Map reply.
class MathService {
  /// Must match `CHANNEL_02` in MainActivity.kt / `channel02` in AppDelegate.swift.
  static const String channelName = 'lab.platform_code_lab/lesson_02';

  MathService({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName);

  final MethodChannel _channel;

  /// Sends `{"a": a, "b": b}`.
  ///
  /// `num` is intentional: pass `5` and native sees an int; pass `5.0` and it
  /// sees a double. Declaring the parameter `double` would hide that difference
  /// behind an implicit conversion.
  Future<MathReply> compute({required num a, required num b}) async {
    final Map<String, dynamic>? reply = await _channel
        .invokeMapMethod<String, dynamic>('compute', <String, dynamic>{
          'a': a,
          'b': b,
        });

    if (reply == null) {
      throw PlatformException(
        code: 'NULL_REPLY',
        message: 'Native returned null instead of a Map.',
      );
    }
    return MathReply.fromMap(reply);
  }
}
