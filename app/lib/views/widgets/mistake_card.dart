import 'package:flutter/material.dart';

import '../../core/utils/formatters.dart';
import '../../data/models/mistake_views.dart';
import 'box_progress.dart';
import 'mistake_type_style.dart';

class MistakeCard extends StatelessWidget {
  const MistakeCard({super.key, required this.item, this.onTap});

  final MistakeListItem item;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mistake = item.mistake;
    final now = DateTime.now();
    final isDue = mistake.isDueAt(now);
    final subjectColor = colorFromHex(item.subjectColorHex);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 5, color: subjectColor),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              mistake.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                          if (mistake.isDirty)
                            Tooltip(
                              message: 'Not synced yet',
                              child: Icon(Icons.cloud_upload_outlined, size: 18, color: theme.colorScheme.outline),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.topicName == null ? item.subjectName : '${item.subjectName} · ${item.topicName}',
                        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          MistakeTypeChip(type: mistake.mistakeType),
                          const SizedBox(width: 8),
                          _SeverityDots(severity: mistake.severity),
                          const Spacer(),
                          Text(
                            mistake.isMastered ? 'Mastered' : describeNextReview(mistake.nextReviewAt, now),
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: isDue ? theme.colorScheme.error : theme.colorScheme.onSurfaceVariant,
                              fontWeight: isDue ? FontWeight.w700 : null,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      BoxProgress(box: mistake.box, mastered: mistake.isMastered, height: 4),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SeverityDots extends StatelessWidget {
  const _SeverityDots({required this.severity});

  final int severity;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.error;
    return Semantics(
      label: 'Severity $severity of 3',
      excludeSemantics: true,
      child: Row(
        children: [
          for (var i = 1; i <= 3; i++)
            Padding(
              padding: const EdgeInsets.only(right: 2),
              child: Icon(Icons.circle, size: 8, color: i <= severity ? color : color.withValues(alpha: 0.2)),
            ),
        ],
      ),
    );
  }
}
