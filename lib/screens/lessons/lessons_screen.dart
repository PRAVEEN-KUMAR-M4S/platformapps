import 'package:flutter/material.dart';

import '../../lesson_catalog.dart';
import '../../models/lesson.dart';

/// The teaching side of the app, unchanged from the lab: one screen per lesson,
/// grouped by level. Reachable signed out as well.
class LessonsScreen extends StatelessWidget {
  const LessonsScreen({super.key});

  static String _levelTitle(int level) {
    switch (level) {
      case 1:
        return 'Level 1 · Basics';
      case 2:
        return 'Level 2 · Intermediate';
      default:
        return 'Level 3 · Native call screen (Android only)';
    }
  }

  @override
  Widget build(BuildContext context) {
    final Map<int, List<Lesson>> byLevel = <int, List<Lesson>>{};
    for (final Lesson lesson in lessonCatalog) {
      byLevel.putIfAbsent(lesson.level, () => <Lesson>[]).add(lesson);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Lessons')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              'One screen per lesson. Each screen shows the live channel result and '
              'the exact native file that answers it. These are teaching screens — the '
              'Calls tab is the product.',
            ),
          ),
          for (final int level in byLevel.keys) ...<Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(
                _levelTitle(level),
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            for (final Lesson lesson in byLevel[level]!)
              ListTile(
                leading: CircleAvatar(radius: 16, child: Text('${lesson.number}')),
                title: Text(lesson.title),
                subtitle: Text(lesson.subtitle),
                trailing: lesson.isAvailable
                    ? const Icon(Icons.chevron_right)
                    : const Chip(label: Text('next')),
                enabled: lesson.isAvailable,
                onTap: lesson.isAvailable
                    ? () => Navigator.of(context).push(
                          MaterialPageRoute<void>(builder: lesson.builder!),
                        )
                    : null,
              ),
          ],
        ],
      ),
    );
  }
}
