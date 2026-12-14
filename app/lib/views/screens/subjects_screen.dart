import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/formatters.dart';
import '../../data/models/subject_summary.dart';
import '../../data/repositories/subject_repository.dart';
import '../../services/sync_service.dart';
import '../../viewmodels/subjects_viewmodel.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/sync_status_button.dart';
import 'subject_detail_screen.dart';
import 'subject_form_sheet.dart';

class SubjectsScreen extends StatelessWidget {
  const SubjectsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => SubjectsViewModel(context.read<SubjectRepository>())..load(),
      child: const _SubjectsView(),
    );
  }
}

class _SubjectsView extends StatelessWidget {
  const _SubjectsView();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SubjectsViewModel>();

    return Scaffold(
      appBar: AppBar(title: const Text('Subjects'), actions: const [SyncStatusButton()]),
      floatingActionButton: vm.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => showSubjectForm(context),
              icon: const Icon(Icons.add),
              label: const Text('Subject'),
            ),
      body: vm.isLoading
          ? const Center(child: CircularProgressIndicator())
          : vm.isEmpty
              ? EmptyStateView(
                  icon: Icons.folder_open_outlined,
                  title: 'No subjects yet',
                  message: 'Add the subjects you are studying. Mistakes are grouped by subject and topic.',
                  actionLabel: 'Add subject',
                  onAction: () => showSubjectForm(context),
                )
              : RefreshIndicator(
                  onRefresh: () => context.read<SyncService>().syncNow(),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    itemCount: vm.subjects.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, i) => _SubjectCard(summary: vm.subjects[i]),
                  ),
                ),
    );
  }
}

class _SubjectCard extends StatelessWidget {
  const _SubjectCard({required this.summary});

  final SubjectSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subject = summary.subject;
    final color = colorFromHex(subject.colorHex);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => SubjectDetailScreen(subjectId: subject.id)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: color,
                    foregroundColor: Colors.white,
                    child: Text(subject.name.characters.first.toUpperCase()),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(subject.name, style: theme.textTheme.titleMedium),
                        Text(
                          '${summary.topicCount} topics · ${summary.mistakeCount} mistakes',
                          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  if (subject.isDirty)
                    Tooltip(
                      message: 'Not synced yet',
                      child: Icon(Icons.cloud_upload_outlined, size: 18, color: theme.colorScheme.outline),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: summary.masteredRatio,
                  minHeight: 6,
                  color: color,
                  backgroundColor: color.withValues(alpha: 0.15),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  _InfoChip(
                    icon: Icons.check_circle_outline,
                    text: '${summary.masteredCount}/${summary.mistakeCount} mastered',
                  ),
                  if (summary.dueCount > 0)
                    _InfoChip(icon: Icons.schedule, text: '${summary.dueCount} due', highlight: true),
                  if (subject.examDate != null)
                    _InfoChip(icon: Icons.event_outlined, text: describeExam(subject.examDate!)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({required this.icon, required this.text, this.highlight = false});

  final IconData icon;
  final String text;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = highlight ? scheme.error : scheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 4),
        Text(text, style: TextStyle(fontSize: 12, color: color, fontWeight: highlight ? FontWeight.w600 : null)),
      ],
    );
  }
}
