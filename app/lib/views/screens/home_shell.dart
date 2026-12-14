import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/network/api_client.dart';
import '../../core/utils/formatters.dart';
import '../../services/connectivity_service.dart';
import '../../services/sync_service.dart';
import '../../viewmodels/auth_viewmodel.dart';
import 'dashboard_screen.dart';
import 'mistake_list_screen.dart';
import 'subjects_screen.dart';
import 'sync_issues_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _index = 0;
  late final SyncService _sync;

  @override
  void initState() {
    super.initState();
    // The shell is only shown while signed in, so sync lives as long as it does.
    _sync = context.read<SyncService>()..start();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sync.stop();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _sync.sync();
  }

  static const _destinations = [
    NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Home'),
    NavigationDestination(icon: Icon(Icons.list_alt_outlined), selectedIcon: Icon(Icons.list_alt), label: 'Mistakes'),
    NavigationDestination(icon: Icon(Icons.folder_outlined), selectedIcon: Icon(Icons.folder), label: 'Subjects'),
    NavigationDestination(icon: Icon(Icons.insights_outlined), selectedIcon: Icon(Icons.insights), label: 'Insights'),
    NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'Settings'),
  ];

  @override
  Widget build(BuildContext context) {
    final pages = [
      DashboardScreen(onSeeAllMistakes: () => setState(() => _index = 1)),
      const MistakeListScreen(),
      const SubjectsScreen(),
      const _PlaceholderPage(title: 'Insights', icon: Icons.insights_outlined),
      const _SettingsPage(),
    ];

    return Scaffold(
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: _destinations,
      ),
    );
  }
}

class _PlaceholderPage extends StatelessWidget {
  const _PlaceholderPage({required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(child: Icon(icon, size: 64, color: Theme.of(context).colorScheme.outline)),
    );
  }
}

class _SettingsPage extends StatelessWidget {
  const _SettingsPage();

  String _syncSummary(SyncService sync) {
    final last = sync.lastSyncedAt == null ? 'Not synced yet' : 'Last synced ${describeAgo(sync.lastSyncedAt!)}';
    if (sync.pendingCount == 0) return last;
    return '$last · ${sync.pendingCount} waiting';
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final pending = context.read<SyncService>().pendingCount;
    final message = pending == 0
        ? 'Your data on this device will be removed. It stays saved on the server.'
        : '$pending ${pending == 1 ? 'change has' : 'changes have'} not reached the server yet and will be lost. '
            'Sync first to keep them.';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Log out?'),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Log out')),
        ],
      ),
    );
    if (ok == true && context.mounted) await context.read<AuthViewModel>().logout();
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthViewModel>().user;
    final isOnline = context.watch<ConnectivityService>().isOnline;
    final baseUrl = context.read<ApiClient>().baseUrl;
    final sync = context.watch<SyncService>();

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          ListTile(
            leading: const CircleAvatar(child: Icon(Icons.person)),
            title: Text(user?.name ?? ''),
            subtitle: Text(user?.email ?? ''),
          ),
          const Divider(),
          ListTile(
            leading: Icon(isOnline ? Icons.wifi : Icons.wifi_off),
            title: Text(isOnline ? 'Online' : 'Offline'),
            subtitle: Text(baseUrl),
          ),
          ListTile(
            leading: const Icon(Icons.sync),
            title: const Text('Sync now'),
            subtitle: Text(_syncSummary(sync)),
            trailing: sync.isSyncing
                ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : null,
            onTap: sync.isSyncing ? null : () => context.read<SyncService>().syncNow(),
          ),
          if (sync.issueCount > 0)
            ListTile(
              leading: Icon(Icons.sync_problem_outlined, color: Theme.of(context).colorScheme.error),
              title: const Text('Sync issues'),
              subtitle: Text('${sync.issueCount} to review'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SyncIssuesScreen())),
            ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Log out'),
            onTap: () => _confirmLogout(context),
          ),
        ],
      ),
    );
  }
}
