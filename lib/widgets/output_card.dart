import 'package:flutter/material.dart';

/// Minimal monospace output area. `lines` is rebuilt on every call so the
/// screen reads like a console: request, native reply, decoded value.
class OutputCard extends StatelessWidget {
  const OutputCard({
    super.key,
    required this.title,
    required this.lines,
    this.isError = false,
  });

  final String title;
  final List<String> lines;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      color: isError
          ? theme.colorScheme.errorContainer
          : theme.colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(title, style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            if (lines.isEmpty)
              Text('—', style: theme.textTheme.bodySmall)
            else
              for (final String line in lines)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: SelectableText(
                    line,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                      height: 1.4,
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
