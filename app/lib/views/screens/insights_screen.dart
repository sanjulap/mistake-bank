import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/utils/formatters.dart';
import '../../data/models/enums.dart';
import '../../data/models/insights_data.dart';
import '../../data/repositories/stats_repository.dart';
import '../../data/repositories/subject_repository.dart';
import '../../services/sync_service.dart';
import '../../viewmodels/insights_viewmodel.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/mistake_type_style.dart';
import '../widgets/review_result_style.dart';
import '../widgets/sync_status_button.dart';
import 'mistake_list_screen.dart';

class InsightsScreen extends StatelessWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => InsightsViewModel(context.read<StatsRepository>(), context.read<SubjectRepository>())..load(),
      child: const _InsightsView(),
    );
  }
}

class _InsightsView extends StatelessWidget {
  const _InsightsView();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<InsightsViewModel>();
    final data = vm.data;

    return Scaffold(
      appBar: AppBar(title: const Text('Insights'), actions: const [SyncStatusButton()]),
      body: vm.isLoading
          ? const Center(child: CircularProgressIndicator())
          : vm.subjects.isEmpty
              ? const EmptyStateView(
                  icon: Icons.insights_outlined,
                  title: 'No insights yet',
                  message: 'Add a subject and log a few mistakes. Patterns in why you make them will show up here.',
                )
              : RefreshIndicator(
                  onRefresh: () => context.read<SyncService>().syncNow(),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(0, 4, 0, 32),
                    children: [
                      _SubjectFilter(vm: vm),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: data.totalMistakes == 0
                            ? const Padding(
                                padding: EdgeInsets.only(top: 48),
                                child: EmptyStateView(
                                  icon: Icons.edit_note,
                                  title: 'No mistakes here yet',
                                  message: 'Log mistakes in this subject to see where they come from.',
                                ),
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _TypeBreakdownCard(types: data.types),
                                  const SizedBox(height: 12),
                                  _WeakTopicsCard(topics: data.weakTopics),
                                  const SizedBox(height: 12),
                                  _WeeklyReviewsCard(data: data),
                                ],
                              ),
                      ),
                    ],
                  ),
                ),
    );
  }
}

class _SubjectFilter extends StatelessWidget {
  const _SubjectFilter({required this.vm});

  final InsightsViewModel vm;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        children: [
          ChoiceChip(
            label: const Text('All subjects'),
            selected: vm.subjectId == null,
            onSelected: (_) => vm.setSubject(null),
          ),
          for (final s in vm.subjects) ...[
            const SizedBox(width: 8),
            ChoiceChip(
              avatar: Icon(Icons.circle, size: 12, color: colorFromHex(s.colorHex)),
              label: Text(s.name),
              selected: vm.subjectId == s.id,
              onSelected: (_) => vm.setSubject(s.id),
            ),
          ],
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, this.subtitle, required this.child});

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.titleMedium),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              Text(
                subtitle!,
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: 16),
            child,
          ],
        ),
      ),
    );
  }
}

String _percent(int part, int whole) => whole == 0 ? '0%' : '${(part * 100 / whole).round()}%';

class _TypeBreakdownCard extends StatelessWidget {
  const _TypeBreakdownCard({required this.types});

  final List<TypeShare> types;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = types.fold(0, (sum, t) => sum + t.count);
    final top = types.first;

    return _SectionCard(
      title: 'Why you make mistakes',
      subtitle: '${_percent(top.count, total)} are ${top.type.label.toLowerCase()}: ${top.type.description.toLowerCase()}.',
      child: Row(
        children: [
          Semantics(
            label: types.map((t) => '${t.type.label} ${_percent(t.count, total)}').join(', '),
            excludeSemantics: true,
            child: SizedBox.square(
              dimension: 136,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  PieChart(
                    PieChartData(
                      sectionsSpace: 2,
                      centerSpaceRadius: 38,
                      startDegreeOffset: -90,
                      pieTouchData: PieTouchData(enabled: false),
                      sections: [
                        for (final t in types)
                          PieChartSectionData(value: t.count.toDouble(), color: t.type.color, radius: 26, showTitle: false),
                      ],
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('$total', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                      Text('mistakes', style: theme.textTheme.labelSmall),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              children: [
                for (final t in types)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: [
                        Icon(t.type.icon, size: 16, color: t.type.color),
                        const SizedBox(width: 6),
                        Expanded(child: Text(t.type.label, style: theme.textTheme.bodyMedium)),
                        Text(_percent(t.count, total), style: theme.textTheme.labelLarge),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WeakTopicsCard extends StatelessWidget {
  const _WeakTopicsCard({required this.topics});

  final List<TopicWeakness> topics;

  void _open(BuildContext context, TopicWeakness t) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => MistakeListScreen(
        subjectId: t.subjectId,
        topicId: t.topicId,
        title: t.topicName ?? t.subjectName,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final most = topics.isEmpty ? 1 : topics.map((t) => t.active).reduce(math.max);

    return _SectionCard(
      title: 'Weakest topics',
      subtitle: 'Most mistakes still being learned, then most misses in the last ${InsightsData.missWindowDays} days.',
      child: topics.isEmpty
          ? Text('Everything here is mastered.', style: theme.textTheme.bodyMedium)
          : Column(
              children: [
                for (final t in topics)
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => _open(context, t),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  t.topicName ?? 'No topic',
                                  style: theme.textTheme.bodyLarge,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text('${t.active} of ${t.total} active', style: theme.textTheme.labelMedium),
                            ],
                          ),
                          Text(
                            t.recentMisses == 0
                                ? t.subjectName
                                : '${t.subjectName} · missed ${t.recentMisses} '
                                    '${t.recentMisses == 1 ? 'time' : 'times'} recently',
                            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: t.active / most,
                              minHeight: 6,
                              color: colorFromHex(t.subjectColorHex),
                              backgroundColor: colorFromHex(t.subjectColorHex).withValues(alpha: 0.15),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _WeeklyReviewsCard extends StatelessWidget {
  const _WeeklyReviewsCard({required this.data});

  final InsightsData data;

  static const _order = [ReviewResult.got, ReviewResult.partly, ReviewResult.missed];

  int _count(WeekReviews w, ReviewResult r) => switch (r) {
        ReviewResult.got => w.got,
        ReviewResult.partly => w.partly,
        ReviewResult.missed => w.missed,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final weeks = data.weeks;
    final recall = data.recallRate;
    final highest = weeks.map((w) => w.total).fold(0, math.max);
    // Round the axis up to a whole step so the grid lines land on whole numbers.
    final step = math.max(1, (highest / 4).ceil());
    final maxY = math.max(step * 4, 4).toDouble();
    final dayMonth = DateFormat('d/M');

    return _SectionCard(
      title: 'Reviews per week',
      subtitle: recall == null
          ? 'No reviews in the last ${weeks.length} weeks.'
          : '${data.totalReviews} ${data.totalReviews == 1 ? 'review' : 'reviews'} in ${weeks.length} weeks · '
              '${(recall * 100).round()}% got it',
      child: Column(
        children: [
          Semantics(
            label: 'Reviews per week: ${weeks.map((w) => '${w.total} in the week of ${dayMonth.format(w.weekStart)}').join(', ')}',
            excludeSemantics: true,
            child: SizedBox(
              height: 180,
              child: BarChart(
                BarChartData(
                  maxY: maxY,
                  alignment: BarChartAlignment.spaceAround,
                  borderData: FlBorderData(show: false),
                  gridData: FlGridData(
                    drawVerticalLine: false,
                    horizontalInterval: step.toDouble(),
                    getDrawingHorizontalLine: (_) => FlLine(color: scheme.outlineVariant, strokeWidth: 0.5),
                  ),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(),
                    rightTitles: const AxisTitles(),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 28,
                        interval: step.toDouble(),
                        getTitlesWidget: (value, meta) => SideTitleWidget(
                          meta: meta,
                          child: Text('${value.toInt()}', style: theme.textTheme.labelSmall),
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 24,
                        getTitlesWidget: (value, meta) {
                          final i = value.toInt();
                          final isLast = i == weeks.length - 1;
                          return SideTitleWidget(
                            meta: meta,
                            child: Text(
                              isLast ? 'This wk' : dayMonth.format(weeks[i].weekStart),
                              style: theme.textTheme.labelSmall,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barTouchData: BarTouchData(
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipColor: (_) => scheme.inverseSurface,
                      getTooltipItem: (group, groupIndex, rod, rodIndex) {
                        final w = weeks[groupIndex];
                        return BarTooltipItem(
                          'Week of ${dayMonth.format(w.weekStart)}\n',
                          TextStyle(color: scheme.onInverseSurface, fontWeight: FontWeight.w600, fontSize: 12),
                          children: [
                            TextSpan(
                              text: '${w.got} got · ${w.partly} partly · ${w.missed} missed',
                              style: TextStyle(color: scheme.onInverseSurface, fontSize: 12),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                  barGroups: [
                    for (var i = 0; i < weeks.length; i++) _group(i, weeks[i], scheme),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            children: [
              for (final r in _order)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.square_rounded, size: 12, color: r.color(scheme)),
                    const SizedBox(width: 4),
                    Text(r.label, style: theme.textTheme.bodySmall),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// One stacked bar: got at the bottom, then partly, then missed.
  BarChartGroupData _group(int x, WeekReviews week, ColorScheme scheme) {
    final stack = <BarChartRodStackItem>[];
    var from = 0.0;
    for (final r in _order) {
      final n = _count(week, r);
      if (n == 0) continue;
      stack.add(BarChartRodStackItem(from, from + n, r.color(scheme)));
      from += n;
    }
    return BarChartGroupData(
      x: x,
      barRods: [
        BarChartRodData(
          toY: from,
          width: 18,
          color: Colors.transparent,
          rodStackItems: stack,
          borderRadius: BorderRadius.circular(4),
        ),
      ],
    );
  }
}
