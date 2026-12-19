import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/formatters.dart';
import '../../data/models/subject_summary.dart';
import '../../data/repositories/subject_repository.dart';
import '../../viewmodels/subject_detail_viewmodel.dart';
import '../widgets/dialogs.dart';
import 'mistake_form_screen.dart';
import 'mistake_list_screen.dart';
import 'subject_form_sheet.dart';

class SubjectDetailScreen extends StatelessWidget {
  const SubjectDetailScreen({super.key, required this.subjectId});

  final String subjectId;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => SubjectDetailViewModel(context.read<SubjectRepository>(), subjectId)..load(),
      child: const _SubjectDetailView(),
    );
  }
}

enum _SubjectAction { edit, delete }

class _SubjectDetailView extends StatelessWidget {
  const _SubjectDetailView();

  Future<void> _onAction(BuildContext context, _SubjectAction action) async {
    final vm = context.read<SubjectDetailViewModel>();
    final summary = vm.summary;
    if (summary == null) return;

    switch (action) {
      case _SubjectAction.edit:
        await showSubjectForm(context, subject: summary.subject);
      case _SubjectAction.delete:
        final confirmed = await showConfirmDialog(
          context,
          title: 'Delete ${summary.subject.name}?',
          message: 'This also deletes its ${summary.topicCount} topics and ${summary.mistakeCount} mistakes, '
              'including their review history.',
        );
        if (!confirmed || !context.mounted) return;
        await vm.deleteSubject();
        if (context.mounted) Navigator.pop(context);
    }
  }

  void _addTopic(BuildContext context) {
    final vm = context.read<SubjectDetailViewModel>();
    showTextInputDialog(context, title: 'New topic', label: 'Topic name', confirmLabel: 'Add', onSubmit: vm.addTopic);
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SubjectDetailViewModel>();
    final summary = vm.summary;

    if (vm.isLoading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (summary == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: Text('This subject no longer exists.')));
    }

    final subject = summary.subject;
    final color = colorFromHex(subject.colorHex);

    return Scaffold(
      appBar: AppBar(
        title: Text(subject.name),
        actions: [
          PopupMenuButton<_SubjectAction>(
            onSelected: (a) => _onAction(context, a),
            itemBuilder: (_) => const [
              PopupMenuItem(value: _SubjectAction.edit, child: ListTile(leading: Icon(Icons.edit_outlined), title: Text('Edit'))),
              PopupMenuItem(value: _SubjectAction.delete, child: ListTile(leading: Icon(Icons.delete_outline), title: Text('Delete'))),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => MistakeFormScreen(initialSubjectId: subject.id)),
        ),
        icon: const Icon(Icons.add),
        label: const Text('Mistake'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          _StatsCard(summary: summary, color: color),
          const SizedBox(height: 12),
          FilledButton.tonalIcon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => MistakeListScreen(subjectId: subject.id, title: subject.name)),
            ),
            icon: const Icon(Icons.list_alt),
            label: Text(summary.mistakeCount == 1 ? 'View 1 mistake' : 'View ${summary.mistakeCount} mistakes'),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(child: Text('Topics', style: Theme.of(context).textTheme.titleMedium)),
              TextButton.icon(onPressed: () => _addTopic(context), icon: const Icon(Icons.add), label: const Text('Add topic')),
            ],
          ),
          if (vm.topics.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'No topics yet. Topics are optional and help you see which areas cause the most mistakes.',
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            )
          else
            Card(
              child: Column(
                children: [
                  for (final t in vm.topics) _TopicTile(topic: t, subjectName: subject.name),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _StatsCard extends StatelessWidget {
  const _StatsCard({required this.summary, required this.color});

  final SubjectSummary summary;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final examDate = summary.subject.examDate;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _Stat(value: summary.mistakeCount, label: 'Mistakes'),
                _Stat(value: summary.dueCount, label: 'Due now'),
                _Stat(value: summary.masteredCount, label: 'Mastered'),
              ],
            ),
            if (examDate != null) ...[
              const Divider(height: 28),
              Row(
                children: [
                  Icon(Icons.event_outlined, color: color),
                  const SizedBox(width: 8),
                  Text('${describeExam(examDate)} · ${formatDate(examDate)}'),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text('$value', style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
        Text(label, style: theme.textTheme.bodySmall),
      ],
    );
  }
}

enum _TopicAction { rename, delete }

class _TopicTile extends StatelessWidget {
  const _TopicTile({required this.topic, required this.subjectName});

  final TopicSummary topic;
  final String subjectName;

  Future<void> _onAction(BuildContext context, _TopicAction action) async {
    final vm = context.read<SubjectDetailViewModel>();
    switch (action) {
      case _TopicAction.rename:
        await showTextInputDialog(
          context,
          title: 'Rename topic',
          label: 'Topic name',
          initialValue: topic.topic.name,
          onSubmit: (name) => vm.renameTopic(topic.topic, name),
        );
      case _TopicAction.delete:
        final confirmed = await showConfirmDialog(
          context,
          title: 'Delete ${topic.topic.name}?',
          message: topic.mistakeCount == 0
              ? 'This topic has no mistakes.'
              : 'Its ${topic.mistakeCount} mistakes will stay in $subjectName without a topic.',
        );
        if (confirmed) await vm.deleteTopic(topic.topic);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: const Icon(Icons.label_outline),
      title: Text(topic.topic.name),
      subtitle: Text(topic.mistakeCount == 1 ? '1 mistake' : '${topic.mistakeCount} mistakes'),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => MistakeListScreen(
            subjectId: topic.topic.subjectId,
            topicId: topic.topic.id,
            title: topic.topic.name,
          ),
        ),
      ),
      trailing: PopupMenuButton<_TopicAction>(
        onSelected: (a) => _onAction(context, a),
        itemBuilder: (_) => const [
          PopupMenuItem(value: _TopicAction.rename, child: Text('Rename')),
          PopupMenuItem(value: _TopicAction.delete, child: Text('Delete')),
        ],
      ),
    );
  }
}
