import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/local/outbox_dao.dart';
import '../../data/models/sync_models.dart';
import '../../data/remote/sync_api.dart';
import '../../data/repositories/mistake_repository.dart';
import '../../data/repositories/review_repository.dart';
import '../../data/repositories/subject_repository.dart';
import '../../data/repositories/sync_repository.dart';
import '../../services/change_bus.dart';
import '../../services/sync_service.dart';
import '../../viewmodels/sync_issues_viewmodel.dart';
import '../widgets/dialogs.dart';
import '../widgets/empty_state_view.dart';

/// Conflicts and refused changes that need the user to decide.
class SyncIssuesScreen extends StatelessWidget {
  const SyncIssuesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => SyncIssuesViewModel(
        repository: context.read<SyncRepository>(),
        api: context.read<SyncApi>(),
        subjects: context.read<SubjectRepository>(),
        mistakes: context.read<MistakeRepository>(),
        reviews: context.read<ReviewRepository>(),
        sync: context.read<SyncService>(),
        bus: context.read<ChangeBus>(),
      )..load(),
      child: const _SyncIssuesView(),
    );
  }
}

class _SyncIssuesView extends StatelessWidget {
  const _SyncIssuesView();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SyncIssuesViewModel>();
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Sync issues')),
      body: vm.isLoading
          ? const Center(child: CircularProgressIndicator())
          : vm.isEmpty
              ? const EmptyStateView(
                  icon: Icons.cloud_done_outlined,
                  title: 'Nothing to resolve',
                  message: 'All your changes have reached the server.',
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (vm.conflicts.isNotEmpty) ...[
                      Text('Changed on another device', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Text(
                        'These items were edited here and on another device. Choose which version to keep.',
                        style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 12),
                      for (final c in vm.conflicts) _ConflictCard(conflict: c),
                    ],
                    if (vm.issues.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(child: Text('Not accepted by the server', style: theme.textTheme.titleMedium)),
                          TextButton.icon(
                            onPressed: vm.retryAll,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Retry'),
                          ),
                        ],
                      ),
                      Text(
                        'Edit the item to fix the problem, or discard the change.',
                        style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 12),
                      for (final i in vm.issues) _IssueCard(issue: i),
                    ],
                  ],
                ),
    );
  }
}

String _entityLabel(String entity) => switch (entity) {
      OutboxEntity.subject => 'Subject',
      OutboxEntity.topic => 'Topic',
      OutboxEntity.mistake => 'Mistake',
      OutboxEntity.review => 'Review',
      _ => 'Item',
    };

class _ConflictCard extends StatelessWidget {
  const _ConflictCard({required this.conflict});

  final SyncConflict conflict;

  @override
  Widget build(BuildContext context) {
    final vm = context.read<SyncIssuesViewModel>();
    final busy = context.select<SyncIssuesViewModel, bool>((vm) => vm.isBusy('c${conflict.id}'));
    final theme = Theme.of(context);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_entityLabel(conflict.entity).toUpperCase(), style: theme.textTheme.labelSmall),
            Text(conflict.title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            if (conflict.diffs.isEmpty)
              const Text('Both versions have the same content.')
            else
              Table(
                columnWidths: const {0: IntrinsicColumnWidth(), 1: FlexColumnWidth(), 2: FlexColumnWidth()},
                defaultVerticalAlignment: TableCellVerticalAlignment.top,
                children: [
                  TableRow(
                    children: [
                      const SizedBox(),
                      _Cell('This device', style: theme.textTheme.labelMedium),
                      _Cell('Server', style: theme.textTheme.labelMedium),
                    ],
                  ),
                  for (final d in conflict.diffs)
                    TableRow(
                      children: [
                        _Cell(d.label, style: theme.textTheme.labelMedium),
                        _Cell(d.local),
                        _Cell(d.server),
                      ],
                    ),
                ],
              ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(onPressed: busy ? null : () => vm.useServer(conflict), child: const Text('Use server')),
                const SizedBox(width: 8),
                // The theme's full-width minimum size has no width limit inside a Row.
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                  onPressed: busy ? null : () => vm.keepLocal(conflict),
                  child: const Text('Keep mine'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell(this.text, {this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(0, 4, 12, 4),
        child: Text(text, style: style, maxLines: 4, overflow: TextOverflow.ellipsis),
      );
}

class _IssueCard extends StatelessWidget {
  const _IssueCard({required this.issue});

  final SyncIssue issue;

  Future<void> _discard(BuildContext context) async {
    final isNew = issue.entry.operation == OutboxOperation.create;
    final ok = await showConfirmDialog(
      context,
      title: 'Discard this change?',
      message: isNew
          ? issue.entry.entity == OutboxEntity.review
              ? 'This review has never been saved on the server. It will be undone on this device.'
              : 'This ${_entityLabel(issue.entry.entity).toLowerCase()} has never been saved on the server. '
                  'It will be removed from this device.'
          : 'Your change will be undone and the server version restored.',
      confirmLabel: 'Discard',
    );
    if (!ok || !context.mounted) return;
    final error = await context.read<SyncIssuesViewModel>().discard(issue);
    if (error != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final entry = issue.entry;
    final busy = context.select<SyncIssuesViewModel, bool>((vm) => vm.isBusy('i${entry.seq}'));
    final theme = Theme.of(context);
    final action = switch (entry.operation) {
      OutboxOperation.create => 'New',
      OutboxOperation.update => 'Edited',
      _ when entry.entity == OutboxEntity.review => 'Undone',
      _ => 'Deleted',
    };

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        leading: Icon(Icons.error_outline, color: theme.colorScheme.error),
        title: Text(issue.title.isEmpty ? _entityLabel(entry.entity) : issue.title),
        subtitle: Text('$action ${_entityLabel(entry.entity).toLowerCase()} · ${entry.lastError}'),
        trailing: busy
            ? const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2))
            : TextButton(onPressed: () => _discard(context), child: const Text('Discard')),
      ),
    );
  }
}
