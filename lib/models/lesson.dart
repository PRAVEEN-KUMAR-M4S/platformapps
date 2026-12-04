import 'package:flutter/material.dart';

/// One lesson row on the home screen.
class Lesson {
  const Lesson({
    required this.number,
    required this.level,
    required this.title,
    required this.subtitle,
    this.builder,
  });

  final int number;
  final int level;
  final String title;

  /// One line describing the native mechanism, e.g. "EventChannel: native -> Dart stream".
  final String subtitle;

  /// Null while the lesson is not implemented yet; the home screen then shows it as "next".
  final WidgetBuilder? builder;

  bool get isAvailable => builder != null;
}
