import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/formatters.dart';
import '../../services/sync_service.dart';
import '../screens/sync_issues_screen.dart';

/// App bar icon showing the sync state. Tapping it opens the sync details.
class SyncStatusButton extends StatelessWidget {
  const SyncStatusButton({super.key});

  @override
  Widget build(BuildContext context) {
    final sync = context.watch<SyncService>();
    final scheme = Theme.of(context).colorScheme;

    final (IconData icon, Color? color, String label) = switch (sync.status) {
      SyncStatus.syncing => (Icons.sync, null, 'Syncing'),
      SyncStatus.offline => (Icons.cloud_off_outlined, scheme.outline, 'Offline'),
      SyncStatus.error => (Icons.sync_problem_outlined, scheme.error, 'Sync failed'),
      SyncStatus.idle when sync.issueCount > 0 => (Icons.sync_problem_outlined, scheme.error, 'Needs attention'),
      SyncStatus.idle when sync.pendingCount > 0 => (Icons.cloud_upload_outlined, null, 'Changes waiting to sync'),
      SyncStatus.idle => (Icons.cloud_done_outlined, null, 'All changes synced'),
    };

    final badge = sync.issueCount > 0 ? sync.issueCount : sync.pendingCount;

    return IconButton(
      tooltip: label,
      onPressed: () => showSyncSheet(context),
      icon: Badge(
        isLabelVisible: badge > 0 && !sync.isSyncing,
        label: Text('$badge'),
        backgroundColor: sync.issueCount > 0 ? scheme.error : scheme.primary,
        child: sync.isSyncing ? const _SpinningIcon(icon: Icons.sync) : Icon(icon, color: color),
      ),
    );
  }
}

class _SpinningIcon extends StatefulWidget {
  const _SpinningIcon({required this.icon});

  final IconData icon;

  @override
  State<_SpinningIcon> createState() => _SpinningIconState();
}

class _SpinningIconState extends State<_SpinningIcon> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: const Duration(seconds: 1))
    ..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Material's sync icon turns anticlockwise.
    return RotationTransition(turns: ReverseAnimation(_controller), child: Icon(widget.icon));
  }
}

Future<void> showSyncSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (_) => const _SyncSheet(),
  );
}

class _SyncSheet extends StatelessWidget {
  const _SyncSheet();

  @override
  Widget build(BuildContext context) {
    final sync = context.watch<SyncService>();
    final theme = Theme.of(context);

    final title = switch (sync.status) {
      SyncStatus.syncing => 'Syncing…',
      SyncStatus.offline => 'Offline',
      SyncStatus.error => 'Sync failed',
      SyncStatus.idle when sync.issueCount > 0 => 'Needs attention',
      SyncStatus.idle when sync.pendingCount > 0 => 'Changes waiting to sync',
      SyncStatus.idle => 'Up to date',
    };

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              sync.lastSyncedAt == null ? 'Not synced yet' : 'Last synced ${describeAgo(sync.lastSyncedAt!)}',
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            if (sync.message != null) ...[
              const SizedBox(height: 12),
              Text(sync.message!, style: theme.textTheme.bodyMedium),
            ],
            const SizedBox(height: 16),
            _CountRow(icon: Icons.cloud_upload_outlined, label: 'Changes waiting', count: sync.pendingCount),
            _CountRow(icon: Icons.compare_arrows, label: 'Conflicts to resolve', count: sync.conflictCount),
            _CountRow(icon: Icons.error_outline, label: 'Changes the server refused', count: sync.failedCount),
            const SizedBox(height: 16),
            Row(
              children: [
                if (sync.issueCount > 0)
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.pop(context);
                        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SyncIssuesScreen()));
                      },
                      child: const Text('Review issues'),
                    ),
                  ),
                if (sync.issueCount > 0) const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: sync.isSyncing ? null : () => context.read<SyncService>().syncNow(),
                    icon: const Icon(Icons.sync),
                    label: const Text('Sync now'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CountRow extends StatelessWidget {
  const _CountRow({required this.icon, required this.label, required this.count});

  final IconData icon;
  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 20, color: scheme.onSurfaceVariant),
          const SizedBox(width: 12),
          Expanded(child: Text(label)),
          Text('$count', style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
