import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/srs.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/enums.dart';
import '../../data/models/mistake_views.dart';
import '../../data/repositories/mistake_repository.dart';
import '../../data/repositories/review_repository.dart';
import '../../viewmodels/review_session_viewmodel.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/mistake_type_style.dart';
import '../widgets/review_flip_card.dart';

/// Goes through the due mistakes one card at a time: read the question,
/// turn the card, then rate how well it was remembered.
class ReviewSessionScreen extends StatelessWidget {
  const ReviewSessionScreen({super.key, this.subjectId, this.subjectName});

  final String? subjectId;
  final String? subjectName;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => ReviewSessionViewModel(
        mistakes: context.read<MistakeRepository>(),
        reviews: context.read<ReviewRepository>(),
        subjectId: subjectId,
      )..load(),
      child: _ReviewSessionView(title: subjectName == null ? 'Review' : 'Review · $subjectName'),
    );
  }
}

class _ReviewSessionView extends StatelessWidget {
  const _ReviewSessionView({required this.title});

  final String title;

  void _show(BuildContext context, String? message) {
    if (message == null) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ReviewSessionViewModel>();

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (!vm.isEmpty)
            IconButton(
              tooltip: 'Undo last rating',
              icon: const Icon(Icons.undo),
              onPressed: vm.canUndo
                  ? () async {
                      final message = await vm.undo();
                      if (context.mounted) _show(context, message);
                    }
                  : null,
            ),
        ],
      ),
      body: SafeArea(
        child: switch (vm) {
          _ when vm.isLoading => const Center(child: CircularProgressIndicator()),
          _ when vm.isEmpty => EmptyStateView(
              icon: Icons.task_alt,
              title: 'Nothing to review',
              message: 'No mistakes are due right now. Come back when the next one is due.',
            ),
          _ when vm.isFinished => const _SessionSummary(),
          _ => _CardStage(onMessage: (m) => _show(context, m)),
        },
      ),
    );
  }
}

class _CardStage extends StatelessWidget {
  const _CardStage({required this.onMessage});

  final void Function(String? message) onMessage;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ReviewSessionViewModel>();
    final item = vm.current!;
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        children: [
          Row(
            children: [
              Text('Card ${vm.position + 1} of ${vm.total}', style: theme.textTheme.labelLarge),
              const Spacer(),
              Text('${vm.count(ReviewResult.got)} got it', style: theme.textTheme.labelMedium),
            ],
          ),
          const SizedBox(height: 8),
          TweenAnimationBuilder<double>(
            tween: Tween(end: vm.progress),
            duration: const Duration(milliseconds: 300),
            builder: (context, value, _) => ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(value: value, minHeight: 6),
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: ReviewFlipCard(
              key: ValueKey(item.mistake.id),
              isFlipped: vm.isFlipped,
              onTap: vm.flip,
              front: _CardFront(item: item),
              back: _CardBack(item: item),
            ),
          ),
          const SizedBox(height: 16),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: vm.isFlipped
                ? _RatingButtons(
                    key: const ValueKey('rate'),
                    box: item.mistake.box,
                    status: item.mistake.status,
                    enabled: !vm.isSaving,
                    onRate: (r) async => onMessage(await vm.rate(r)),
                  )
                : FilledButton.icon(
                    key: const ValueKey('show'),
                    onPressed: vm.flip,
                    icon: const Icon(Icons.flip),
                    label: const Text('Show answer'),
                  ),
          ),
        ],
      ),
    );
  }
}

class _CardFront extends StatelessWidget {
  const _CardFront({required this.item});

  final MistakeListItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mistake = item.mistake;

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Chip(
                avatar: Icon(Icons.circle, size: 12, color: colorFromHex(item.subjectColorHex)),
                label: Text(item.topicName == null ? item.subjectName : '${item.subjectName} · ${item.topicName}'),
                visualDensity: VisualDensity.compact,
              ),
              MistakeTypeChip(type: mistake.mistakeType),
            ],
          ),
          const SizedBox(height: 16),
          Text(mistake.title, style: theme.textTheme.titleLarge),
          const SizedBox(height: 12),
          Expanded(
            child: SingleChildScrollView(
              child: Text(mistake.question, style: theme.textTheme.bodyLarge),
            ),
          ),
          const SizedBox(height: 12),
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.touch_app_outlined, size: 18, color: theme.colorScheme.outline),
                const SizedBox(width: 6),
                Text(
                  'Answer it in your head, then tap to check',
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CardBack extends StatelessWidget {
  const _CardBack({required this.item});

  final MistakeListItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mistake = item.mistake;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(mistake.title, style: theme.textTheme.titleMedium),
          const SizedBox(height: 16),
          _AnswerBlock(
            label: 'Correct answer',
            icon: Icons.check,
            color: Colors.green.withValues(alpha: 0.15),
            text: mistake.correctAnswer,
          ),
          if (mistake.myAnswer.isNotEmpty)
            _AnswerBlock(
              label: 'What you answered before',
              icon: Icons.close,
              color: theme.colorScheme.errorContainer,
              text: mistake.myAnswer,
            ),
          if (mistake.fixNote.isNotEmpty)
            _AnswerBlock(
              label: 'How to avoid it',
              icon: Icons.tips_and_updates_outlined,
              color: theme.colorScheme.surfaceContainerHighest,
              text: mistake.fixNote,
            ),
        ],
      ),
    );
  }
}

class _AnswerBlock extends StatelessWidget {
  const _AnswerBlock({required this.label, required this.icon, required this.color, required this.text});

  final String label;
  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16),
              const SizedBox(width: 6),
              Text(label, style: Theme.of(context).textTheme.labelLarge),
            ],
          ),
          const SizedBox(height: 6),
          Text(text, style: Theme.of(context).textTheme.bodyLarge),
        ],
      ),
    );
  }
}

class _RatingButtons extends StatelessWidget {
  const _RatingButtons({
    super.key,
    required this.box,
    required this.status,
    required this.enabled,
    required this.onRate,
  });

  final int box;
  final MistakeStatus status;
  final bool enabled;
  final ValueChanged<ReviewResult> onRate;

  /// When the mistake would come back after this rating, e.g. "4 days".
  String _nextLabel(ReviewResult result) {
    final next = Srs.nextState(box, status, result);
    if (next.status == MistakeStatus.mastered && status != MistakeStatus.mastered) return 'Mastered';
    final days = Srs.intervalDays[next.box];
    return days == 1 ? '1 day' : '$days days';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final options = [
      (ReviewResult.missed, Icons.close, scheme.error),
      (ReviewResult.partly, Icons.adjust, Colors.orange.shade700),
      (ReviewResult.got, Icons.check, Colors.green.shade700),
    ];

    return Row(
      children: [
        for (final (result, icon, color) in options) ...[
          if (result != ReviewResult.missed) const SizedBox(width: 8),
          Expanded(
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: color,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(64),
                padding: const EdgeInsets.symmetric(horizontal: 4),
              ),
              onPressed: enabled ? () => onRate(result) : null,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [Icon(icon, size: 18), const SizedBox(width: 4), Text(result.label)],
                  ),
                  Text(_nextLabel(result), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w400)),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _SessionSummary extends StatelessWidget {
  const _SessionSummary();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ReviewSessionViewModel>();
    final theme = Theme.of(context);
    final mastered = vm.masteredCount;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 40,
              backgroundColor: theme.colorScheme.primaryContainer,
              child: Icon(Icons.emoji_events_outlined, size: 40, color: theme.colorScheme.onPrimaryContainer),
            ),
            const SizedBox(height: 20),
            Text('Session complete', style: theme.textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(
              'You reviewed ${vm.total} ${vm.total == 1 ? 'mistake' : 'mistakes'}.',
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _Tally(label: 'Got it', count: vm.count(ReviewResult.got), color: Colors.green.shade700),
                _Tally(label: 'Partly', count: vm.count(ReviewResult.partly), color: Colors.orange.shade700),
                _Tally(label: 'Missed', count: vm.count(ReviewResult.missed), color: theme.colorScheme.error),
              ],
            ),
            if (mastered > 0) ...[
              const SizedBox(height: 16),
              Text(
                mastered == 1 ? '1 mistake is now mastered.' : '$mastered mistakes are now mastered.',
                style: theme.textTheme.bodyMedium,
              ),
            ],
            const SizedBox(height: 32),
            FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
          ],
        ),
      ),
    );
  }
}

class _Tally extends StatelessWidget {
  const _Tally({required this.label, required this.count, required this.color});

  final String label;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 88,
      child: Column(
        children: [
          Text('$count', style: theme.textTheme.headlineMedium?.copyWith(color: color, fontWeight: FontWeight.w700)),
          Text(label, style: theme.textTheme.labelMedium),
        ],
      ),
    );
  }
}
