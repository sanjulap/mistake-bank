import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/srs.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/enums.dart';
import '../../data/models/mistake_views.dart';
import '../../data/models/review_attempt.dart';
import '../../data/repositories/mistake_repository.dart';
import '../../viewmodels/mistake_detail_viewmodel.dart';
import '../widgets/box_progress.dart';
import '../widgets/dialogs.dart';
import '../widgets/mistake_type_style.dart';
import 'mistake_form_screen.dart';

class MistakeDetailScreen extends StatelessWidget {
  const MistakeDetailScreen({super.key, required this.mistakeId});

  final String mistakeId;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => MistakeDetailViewModel(context.read<MistakeRepository>(), mistakeId)..load(),
      child: const _MistakeDetailView(),
    );
  }
}

enum _Action { edit, toggleMastered, delete }

class _MistakeDetailView extends StatelessWidget {
  const _MistakeDetailView();

  Future<void> _onAction(BuildContext context, _Action action, MistakeDetail detail) async {
    final vm = context.read<MistakeDetailViewModel>();
    final messenger = ScaffoldMessenger.of(context);
    switch (action) {
      case _Action.edit:
        await Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => MistakeFormScreen(mistake: detail.mistake)),
        );
      case _Action.toggleMastered:
        final wasMastered = detail.mistake.isMastered;
        await vm.toggleMastered();
        messenger.showSnackBar(SnackBar(
          content: Text(wasMastered ? 'Back in your reviews, due now' : 'Marked as mastered'),
        ));
      case _Action.delete:
        final confirmed = await showConfirmDialog(
          context,
          title: 'Delete this mistake?',
          message: 'Its review history will be deleted too.',
        );
        if (!confirmed || !context.mounted) return;
        await vm.delete();
        if (context.mounted) Navigator.pop(context);
        messenger.showSnackBar(const SnackBar(content: Text('Mistake deleted')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<MistakeDetailViewModel>();
    final detail = vm.detail;

    if (vm.isLoading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (detail == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: Text('This mistake no longer exists.')));
    }

    final mistake = detail.mistake;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mistake'),
        actions: [
          IconButton(
            tooltip: 'Edit',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => _onAction(context, _Action.edit, detail),
          ),
          PopupMenuButton<_Action>(
            onSelected: (a) => _onAction(context, a, detail),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: _Action.toggleMastered,
                child: ListTile(
                  leading: Icon(mistake.isMastered ? Icons.replay : Icons.check_circle_outline),
                  title: Text(mistake.isMastered ? 'Review again' : 'Mark as mastered'),
                ),
              ),
              const PopupMenuItem(
                value: _Action.delete,
                child: ListTile(leading: Icon(Icons.delete_outline), title: Text('Delete')),
              ),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Chip(
                avatar: Icon(Icons.circle, size: 12, color: colorFromHex(detail.subject.colorHex)),
                label: Text(detail.topic == null ? detail.subject.name : '${detail.subject.name} · ${detail.topic!.name}'),
                visualDensity: VisualDensity.compact,
              ),
              MistakeTypeChip(type: mistake.mistakeType),
              if (mistake.isDirty)
                const Chip(
                  avatar: Icon(Icons.cloud_upload_outlined, size: 16),
                  label: Text('Not synced'),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(mistake.title, style: theme.textTheme.headlineSmall),
          const SizedBox(height: 16),
          _Section(title: 'Question', child: SelectableText(mistake.question)),
          if (mistake.myAnswer.isNotEmpty)
            _Section(
              title: 'My answer',
              color: theme.colorScheme.errorContainer,
              icon: Icons.close,
              child: SelectableText(mistake.myAnswer),
            ),
          _Section(
            title: 'Correct answer',
            color: Colors.green.withValues(alpha: 0.15),
            icon: Icons.check,
            child: SelectableText(mistake.correctAnswer),
          ),
          if (mistake.fixNote.isNotEmpty)
            _Section(title: 'How to avoid it', icon: Icons.tips_and_updates_outlined, child: Text(mistake.fixNote)),
          _ScheduleCard(detail: detail),
          const SizedBox(height: 16),
          _Section(
            title: 'Details',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _InfoRow('Severity', switch (mistake.severity) { 1 => 'Minor', 3 => 'Serious', _ => 'Medium' }),
                if (mistake.source.isNotEmpty) _InfoRow('Source', mistake.source),
                _InfoRow('Logged', formatDateTime(mistake.createdAt)),
                if (mistake.updatedAt.difference(mistake.createdAt).inSeconds > 1)
                  _InfoRow('Last edited', formatDateTime(mistake.updatedAt)),
              ],
            ),
          ),
          if (detail.reviews.isNotEmpty)
            _Section(
              title: 'Review history',
              child: Column(
                children: [
                  for (final r in detail.reviews)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      leading: Icon(
                        switch (r.result) {
                          ReviewResult.got => Icons.check_circle,
                          ReviewResult.partly => Icons.adjust,
                          ReviewResult.missed => Icons.cancel,
                        },
                        color: switch (r.result) {
                          ReviewResult.got => Colors.green,
                          ReviewResult.partly => Colors.orange,
                          ReviewResult.missed => theme.colorScheme.error,
                        },
                      ),
                      title: Text('${r.result.label} · ${_describeOutcome(r)}'),
                      subtitle: Text(formatDateTime(r.reviewedAt)),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// What a review did to the schedule, e.g. "Up to box 3, next in 4 days".
String _describeOutcome(ReviewAttempt r) {
  if (r.statusAfter == MistakeStatus.mastered && r.statusBefore != MistakeStatus.mastered) return 'Mastered';
  final box = r.boxAfter + 1;
  final move = switch (r.boxAfter.compareTo(r.boxBefore)) {
    > 0 => 'Up to box $box',
    < 0 => 'Back to box $box',
    _ => 'Stayed in box $box',
  };
  final days = Srs.intervalDays[r.boxAfter];
  return '$move, next in ${days == 1 ? '1 day' : '$days days'}';
}

class _ScheduleCard extends StatelessWidget {
  const _ScheduleCard({required this.detail});

  final MistakeDetail detail;

  @override
  Widget build(BuildContext context) {
    final mistake = detail.mistake;
    final theme = Theme.of(context);
    final isDue = mistake.isDueAt(DateTime.now());

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  mistake.isMastered ? Icons.emoji_events_outlined : Icons.schedule,
                  color: isDue ? theme.colorScheme.error : theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  mistake.isMastered ? 'Mastered' : describeNextReview(mistake.nextReviewAt),
                  style: theme.textTheme.titleMedium,
                ),
                const Spacer(),
                Text(mistake.reviewCount == 1 ? '1 review' : '${mistake.reviewCount} reviews', style: theme.textTheme.bodySmall),
              ],
            ),
            const SizedBox(height: 14),
            BoxProgress(box: mistake.box, mastered: mistake.isMastered, height: 8, showLabel: true),
            if (!mistake.isMastered) ...[
              const SizedBox(height: 8),
              Text(
                'Next review: ${formatDateTime(mistake.nextReviewAt)}',
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.color, this.icon});

  final String title;
  final Widget child;
  final Color? color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color ?? theme.colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (icon != null) ...[Icon(icon, size: 16), const SizedBox(width: 6)],
                Text(title, style: theme.textTheme.labelLarge),
              ],
            ),
            const SizedBox(height: 6),
            child,
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 100, child: Text(label, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}
