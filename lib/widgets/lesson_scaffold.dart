import 'package:flutter/material.dart';

/// Shared frame for every lesson: the interactive part comes from the lesson
/// screen, and the three teaching sections are always rendered in the same order.
class LessonScaffold extends StatelessWidget {
  const LessonScaffold({
    super.key,
    required this.title,
    required this.summary,
    required this.channelName,
    required this.content,
    required this.howItWorks,
    required this.commonMistakes,
    required this.tryItYourself,
  });

  final String title;
  final String summary;

  /// Printed on screen so a channel-name typo is visible, not just mysterious.
  final String channelName;

  /// Named `content` rather than `children` so the teaching sections can stay
  /// after it in call sites without tripping sort_child_properties_last.
  final List<Widget> content;
  final List<String> howItWorks;
  final List<String> commonMistakes;
  final List<String> tryItYourself;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Text(summary, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              const Icon(Icons.cable, size: 16),
              const SizedBox(width: 6),
              Expanded(
                child: SelectableText(
                  channelName,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ),
            ],
          ),
          const Divider(height: 28),
          ...content,
          const Divider(height: 32),
          _NotesSection(title: 'How it works', items: howItWorks),
          _NotesSection(title: 'Common mistakes', items: commonMistakes),
          _NotesSection(title: 'Try it yourself', items: tryItYourself),
        ],
      ),
    );
  }
}

class _NotesSection extends StatelessWidget {
  const _NotesSection({required this.title, required this.items});

  final String title;
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(title, style: theme.textTheme.titleMedium),
          const SizedBox(height: 6),
          for (int i = 0; i < items.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  SizedBox(
                    width: 22,
                    child: Text(
                      '${i + 1}.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(items[i], style: theme.textTheme.bodySmall),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
