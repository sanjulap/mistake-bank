import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/formatters.dart';
import '../../data/models/dashboard_data.dart';
import '../../data/repositories/mistake_repository.dart';
import '../../data/repositories/stats_repository.dart';
import '../../services/sync_service.dart';
import '../../viewmodels/auth_viewmodel.dart';
import '../../viewmodels/dashboard_viewmodel.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/mastery_ring.dart';
import '../widgets/mistake_card.dart';
import '../widgets/sync_status_button.dart';
import 'mistake_detail_screen.dart';
import 'review_session_screen.dart';
import 'subject_detail_screen.dart';
import 'subject_form_sheet.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key, this.onSeeAllMistakes});

  /// Switches the home shell to the Mistakes tab.
  final VoidCallback? onSeeAllMistakes;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => DashboardViewModel(context.read<StatsRepository>(), context.read<MistakeRepository>())..load(),
      child: _DashboardView(onSeeAllMistakes: onSeeAllMistakes),
    );
  }
}

class _DashboardView extends StatelessWidget {
  const _DashboardView({this.onSeeAllMistakes});

  final VoidCallback? onSeeAllMistakes;

  String _greeting(String? name) {
    final hour = DateTime.now().hour;
    final part = hour < 12 ? 'Good morning' : (hour < 18 ? 'Good afternoon' : 'Good evening');
    final first = name?.trim().split(' ').first ?? '';
    return first.isEmpty ? part : '$part, $first';
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<DashboardViewModel>();
    final name = context.select<AuthViewModel, String?>((a) => a.user?.name);
    final data = vm.data;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(_greeting(name)), actions: const [SyncStatusButton()]),
      body: vm.isLoading
          ? const Center(child: CircularProgressIndicator())
          : !data.hasSubjects
              ? EmptyStateView(
                  icon: Icons.school_outlined,
                  title: 'Welcome to Mistake Bank',
                  message: 'Start by adding a subject you are studying, then log the mistakes you make in it. '
                      'They come back for review just before you would forget them.',
                  actionLabel: 'Add subject',
                  onAction: () => showSubjectForm(context),
                )
              : RefreshIndicator(
                  onRefresh: () => context.read<SyncService>().syncNow(),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                    children: [
                      _DueCard(data: data),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(child: _StatTile(icon: Icons.edit_note, value: data.totalMistakes, label: 'Mistakes')),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _StatTile(icon: Icons.emoji_events_outlined, value: data.masteredCount, label: 'Mastered'),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _StatTile(
                              icon: Icons.local_fire_department_outlined,
                              value: data.streakDays,
                              label: data.streakDays == 1 ? 'Day streak' : 'Days streak',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Text('Mastery by subject', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 4),
                      const _RingLegend(),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 150,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: data.subjects.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 12),
                          itemBuilder: (context, i) => _SubjectRingTile(mastery: data.subjects[i]),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          Expanded(child: Text('Recent mistakes', style: theme.textTheme.titleMedium)),
                          if (vm.recent.isNotEmpty && onSeeAllMistakes != null)
                            TextButton(onPressed: onSeeAllMistakes, child: const Text('See all')),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (vm.recent.isEmpty)
                        Text(
                          'Nothing logged yet. Use the Mistakes tab to add your first one.',
                          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                        )
                      else
                        for (final item in vm.recent)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: MistakeCard(
                              item: item,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => MistakeDetailScreen(mistakeId: item.mistake.id)),
                              ),
                            ),
                          ),
                    ],
                  ),
                ),
    );
  }
}

class _DueCard extends StatelessWidget {
  const _DueCard({required this.data});

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasDue = data.dueCount > 0;

    final String subtitle;
    if (hasDue) {
      subtitle = data.reviewedToday == 0
          ? 'Ready for review'
          : '${data.reviewedToday} reviewed today';
    } else if (data.nextDueAt != null) {
      subtitle = 'Next one ${describeNextReview(data.nextDueAt!).replaceFirst('Due ', '')}';
    } else if (data.totalMistakes == 0) {
      subtitle = 'Log a mistake and it will appear here when it is due.';
    } else {
      subtitle = 'Everything is mastered.';
    }

    return Card(
      color: hasDue ? scheme.primaryContainer : null,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (hasDue) ...[
                  Text(
                    '${data.dueCount}',
                    style: theme.textTheme.displaySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: hasDue ? 6 : 0),
                    child: Text(
                      hasDue ? (data.dueCount == 1 ? 'mistake due' : 'mistakes due') : 'All caught up',
                      style: theme.textTheme.titleLarge?.copyWith(color: hasDue ? scheme.onPrimaryContainer : null),
                    ),
                  ),
                ),
                if (!hasDue) Icon(Icons.task_alt, color: scheme.primary, size: 32),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: hasDue ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
              ),
            ),
            if (hasDue) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ReviewSessionScreen()),
                ),
                icon: const Icon(Icons.play_arrow),
                label: const Text('Start review'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.icon, required this.value, required this.label});

  final IconData icon;
  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: theme.colorScheme.primary),
            const SizedBox(height: 8),
            Text('$value', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            Text(label, style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}

class _RingLegend extends StatelessWidget {
  const _RingLegend();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    Widget dot(double alpha) => Icon(Icons.circle, size: 10, color: color.withValues(alpha: alpha));
    final style = theme.textTheme.bodySmall?.copyWith(color: color);

    return Row(
      children: [
        dot(1),
        const SizedBox(width: 4),
        Text('Mastered', style: style),
        const SizedBox(width: 12),
        dot(0.35),
        const SizedBox(width: 4),
        Text('Learning', style: style),
        const SizedBox(width: 12),
        Expanded(child: Text('Tap a subject to review it', style: style, overflow: TextOverflow.ellipsis)),
      ],
    );
  }
}

class _SubjectRingTile extends StatelessWidget {
  const _SubjectRingTile({required this.mastery});

  final SubjectMastery mastery;

  void _open(BuildContext context) {
    final subject = mastery.subject;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => mastery.due > 0
          ? ReviewSessionScreen(subjectId: subject.id, subjectName: subject.name)
          : SubjectDetailScreen(subjectId: subject.id),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = colorFromHex(mastery.subject.colorHex);
    final percent = (mastery.masteredRatio * 100).round();

    return SizedBox(
      width: 112,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _open(context),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              children: [
                MasteryRing(
                  mastered: mastery.masteredRatio,
                  learning: mastery.learningRatio,
                  color: color,
                  size: 68,
                  semanticsLabel: '${mastery.subject.name}: $percent% mastered, ${mastery.due} due',
                  center: Text('$percent%', style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
                ),
                const SizedBox(height: 8),
                Text(
                  mastery.subject.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge,
                ),
                Text(
                  mastery.due > 0 ? '${mastery.due} due' : '${mastery.total} logged',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: mastery.due > 0 ? theme.colorScheme.error : theme.colorScheme.onSurfaceVariant,
                    fontWeight: mastery.due > 0 ? FontWeight.w700 : null,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
