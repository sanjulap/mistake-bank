import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/formatters.dart';
import '../../data/models/enums.dart';
import '../../data/models/mistake_query.dart';
import '../../data/repositories/mistake_repository.dart';
import '../../data/repositories/subject_repository.dart';
import '../../services/sync_service.dart';
import '../../viewmodels/mistake_list_viewmodel.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/mistake_card.dart';
import '../widgets/mistake_type_style.dart';
import '../widgets/sync_status_button.dart';
import 'mistake_detail_screen.dart';
import 'mistake_form_screen.dart';

/// All mistakes (as a home tab), or the mistakes of one subject or topic when
/// [subjectId] is given.
class MistakeListScreen extends StatelessWidget {
  const MistakeListScreen({super.key, this.subjectId, this.topicId, this.title});

  final String? subjectId;
  final String? topicId;
  final String? title;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => MistakeListViewModel(
        context.read<MistakeRepository>(),
        context.read<SubjectRepository>(),
        subjectId: subjectId,
        topicId: topicId,
      )..load(),
      child: _MistakeListView(title: title ?? 'Mistakes', isScoped: subjectId != null),
    );
  }
}

class _MistakeListView extends StatefulWidget {
  const _MistakeListView({required this.title, required this.isScoped});

  final String title;
  final bool isScoped;

  @override
  State<_MistakeListView> createState() => _MistakeListViewState();
}

class _MistakeListViewState extends State<_MistakeListView> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _openForm(MistakeListViewModel vm) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => MistakeFormScreen(initialSubjectId: vm.query.subjectId)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<MistakeListViewModel>();

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          PopupMenuButton<MistakeSort>(
            tooltip: 'Sort',
            icon: const Icon(Icons.sort),
            initialValue: vm.query.sort,
            onSelected: vm.setSort,
            itemBuilder: (_) => [
              for (final s in MistakeSort.values) CheckedPopupMenuItem(value: s, checked: s == vm.query.sort, child: Text(s.label)),
            ],
          ),
          if (!widget.isScoped) const SyncStatusButton(),
        ],
      ),
      floatingActionButton: vm.hasSubjects
          ? FloatingActionButton.extended(
              onPressed: () => _openForm(vm),
              icon: const Icon(Icons.add),
              label: const Text('Mistake'),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: SearchBar(
              controller: _search,
              hintText: 'Search title, question, source or notes',
              leading: const Icon(Icons.search),
              elevation: const WidgetStatePropertyAll(0),
              onChanged: vm.setSearch,
              trailing: [
                if (_search.text.isNotEmpty)
                  IconButton(
                    tooltip: 'Clear search',
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      _search.clear();
                      vm.setSearch('');
                      setState(() {});
                    },
                  ),
              ],
            ),
          ),
          _FilterBar(vm: vm, showSubjectFilter: !widget.isScoped),
          Expanded(child: _buildList(vm)),
        ],
      ),
    );
  }

  Widget _buildList(MistakeListViewModel vm) {
    if (vm.isLoading) return const Center(child: CircularProgressIndicator());

    if (!vm.hasSubjects) {
      return const EmptyStateView(
        icon: Icons.folder_open_outlined,
        title: 'Add a subject first',
        message: 'Go to the Subjects tab and add what you are studying. Then you can start logging mistakes.',
      );
    }

    if (vm.items.isEmpty) {
      final query = vm.query;
      final filtered = query.search.isNotEmpty ||
          query.type != null ||
          query.status != MistakeFilterStatus.all ||
          (!widget.isScoped && query.subjectId != null);
      return filtered
          ? EmptyStateView(
              icon: Icons.filter_alt_off_outlined,
              title: 'No matching mistakes',
              message: 'Try a different search or clear the filters.',
              actionLabel: 'Clear filters',
              onAction: () {
                _search.clear();
                vm.setSearch('');
                vm.clearFilters(keepScope: widget.isScoped);
              },
            )
          : EmptyStateView(
              icon: Icons.edit_note,
              title: 'No mistakes logged yet',
              message: 'Every wrong answer is a chance to learn. Log it with the correct answer and why it happened.',
              actionLabel: 'Log a mistake',
              onAction: () => _openForm(vm),
            );
    }

    return RefreshIndicator(
      onRefresh: () => context.read<SyncService>().syncNow(),
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
        itemCount: vm.items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, i) {
          final item = vm.items[i];
          return MistakeCard(
            item: item,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => MistakeDetailScreen(mistakeId: item.mistake.id)),
            ),
          );
        },
      ),
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({required this.vm, required this.showSubjectFilter});

  final MistakeListViewModel vm;
  final bool showSubjectFilter;

  @override
  Widget build(BuildContext context) {
    final query = vm.query;
    final selectedSubject = vm.subjects.where((s) => s.id == query.subjectId).firstOrNull;

    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          for (final status in MistakeFilterStatus.values) ...[
            ChoiceChip(
              label: Text(status.label),
              selected: query.status == status,
              onSelected: (_) => vm.setStatus(status),
            ),
            const SizedBox(width: 8),
          ],
          if (showSubjectFilter) ...[
            PopupMenuButton<String?>(
              onSelected: vm.setSubject,
              itemBuilder: (_) => [
                const PopupMenuItem<String?>(value: null, child: Text('All subjects')),
                for (final s in vm.subjects)
                  PopupMenuItem<String?>(
                    value: s.id,
                    child: Row(
                      children: [
                        Icon(Icons.circle, size: 12, color: colorFromHex(s.colorHex)),
                        const SizedBox(width: 8),
                        Text(s.name),
                      ],
                    ),
                  ),
              ],
              child: _DropdownChip(
                label: selectedSubject?.name ?? 'Subject',
                active: selectedSubject != null,
              ),
            ),
            const SizedBox(width: 8),
          ],
          PopupMenuButton<MistakeType?>(
            onSelected: vm.setType,
            itemBuilder: (_) => [
              const PopupMenuItem<MistakeType?>(value: null, child: Text('All types')),
              for (final t in MistakeType.values)
                PopupMenuItem<MistakeType?>(
                  value: t,
                  child: Row(children: [Icon(t.icon, size: 18, color: t.color), const SizedBox(width: 8), Text(t.label)]),
                ),
            ],
            child: _DropdownChip(label: query.type?.label ?? 'Type', active: query.type != null),
          ),
        ],
      ),
    );
  }
}

/// Looks like a filter chip but opens the surrounding popup menu.
class _DropdownChip extends StatelessWidget {
  const _DropdownChip({required this.label, required this.active});

  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: active ? scheme.secondaryContainer : null,
          border: Border.all(color: active ? Colors.transparent : scheme.outlineVariant),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: Theme.of(context).textTheme.labelLarge),
            const Icon(Icons.arrow_drop_down, size: 20),
          ],
        ),
      ),
    );
  }
}
