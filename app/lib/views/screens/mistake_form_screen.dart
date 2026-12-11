import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/formatters.dart';
import '../../core/utils/validators.dart';
import '../../data/models/enums.dart';
import '../../data/models/mistake.dart';
import '../../data/models/mistake_views.dart';
import '../../data/repositories/mistake_repository.dart';
import '../../data/repositories/subject_repository.dart';
import '../../viewmodels/mistake_form_viewmodel.dart';
import '../widgets/dialogs.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/loading_button.dart';
import '../widgets/message_banner.dart';
import '../widgets/mistake_type_selector.dart';

class MistakeFormScreen extends StatelessWidget {
  const MistakeFormScreen({super.key, this.mistake, this.initialSubjectId});

  /// The mistake to edit; null to add a new one.
  final Mistake? mistake;
  final String? initialSubjectId;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => MistakeFormViewModel(
        context.read<MistakeRepository>(),
        context.read<SubjectRepository>(),
        original: mistake,
        initialSubjectId: initialSubjectId,
      )..load(),
      child: const _MistakeFormView(),
    );
  }
}

class _MistakeFormView extends StatefulWidget {
  const _MistakeFormView();

  @override
  State<_MistakeFormView> createState() => _MistakeFormViewState();
}

class _MistakeFormViewState extends State<_MistakeFormView> {
  final _formKey = GlobalKey<FormState>();
  late final Mistake? _original = context.read<MistakeFormViewModel>().original;
  late final _title = TextEditingController(text: _original?.title);
  late final _question = TextEditingController(text: _original?.question);
  late final _myAnswer = TextEditingController(text: _original?.myAnswer);
  late final _correctAnswer = TextEditingController(text: _original?.correctAnswer);
  late final _source = TextEditingController(text: _original?.source);
  late final _fixNote = TextEditingController(text: _original?.fixNote);
  late MistakeType? _type = _original?.mistakeType;
  late int _severity = _original?.severity ?? 2;

  @override
  void dispose() {
    for (final c in [_title, _question, _myAnswer, _correctAnswer, _source, _fixNote]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final vm = context.read<MistakeFormViewModel>();
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();

    final saved = await vm.save(MistakeInput(
      subjectId: vm.subjectId!,
      topicId: vm.topicId,
      title: _title.text,
      question: _question.text,
      myAnswer: _myAnswer.text,
      correctAnswer: _correctAnswer.text,
      mistakeType: _type!,
      source: _source.text,
      severity: _severity,
      fixNote: _fixNote.text,
    ));
    if (saved == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(vm.isEditing ? 'Mistake updated' : 'Mistake saved. First review is tomorrow.')),
    );
    Navigator.pop(context, saved);
  }

  void _addTopic() {
    final vm = context.read<MistakeFormViewModel>();
    showTextInputDialog(context, title: 'New topic', label: 'Topic name', confirmLabel: 'Add', onSubmit: vm.addTopic);
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<MistakeFormViewModel>();
    final title = vm.isEditing ? 'Edit mistake' : 'Log a mistake';

    if (vm.isLoading) {
      return Scaffold(appBar: AppBar(title: Text(title)), body: const Center(child: CircularProgressIndicator()));
    }
    if (vm.subjects.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: const EmptyStateView(
          icon: Icons.folder_open_outlined,
          title: 'Add a subject first',
          message: 'Every mistake belongs to a subject. Add one in the Subjects tab.',
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              if (vm.errorMessage != null) ...[
                MessageBanner(message: vm.errorMessage!),
                const SizedBox(height: 16),
              ],
              const _SectionTitle('Where it belongs'),
              DropdownButtonFormField<String>(
                key: ValueKey('subject-${vm.subjectId}'),
                initialValue: vm.subjectId,
                decoration: const InputDecoration(labelText: 'Subject', prefixIcon: Icon(Icons.folder_outlined)),
                items: [
                  for (final s in vm.subjects)
                    DropdownMenuItem(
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
                onChanged: vm.selectSubject,
                validator: (v) => v == null ? 'Choose a subject' : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String?>(
                      key: ValueKey('topic-${vm.subjectId}-${vm.topicId}-${vm.topics.length}'),
                      initialValue: vm.topicId,
                      decoration: const InputDecoration(labelText: 'Topic (optional)', prefixIcon: Icon(Icons.label_outline)),
                      items: [
                        const DropdownMenuItem<String?>(value: null, child: Text('No topic')),
                        for (final t in vm.topics) DropdownMenuItem<String?>(value: t.topic.id, child: Text(t.topic.name)),
                      ],
                      onChanged: vm.subjectId == null ? null : vm.selectTopic,
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'New topic',
                    onPressed: vm.subjectId == null ? null : _addTopic,
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
              const _SectionTitle('The question'),
              TextFormField(
                controller: _title,
                maxLength: 120,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Short title', hintText: 'e.g. Forgot the 1/2 in s = ut + 1/2 at²'),
                validator: (v) => Validators.length(v, label: 'Title', min: 3, max: 120),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _question,
                minLines: 2,
                maxLines: 6,
                maxLength: 2000,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Question', alignLabelWithHint: true),
                validator: (v) => Validators.length(v, label: 'Question', min: 1, max: 2000),
              ),
              const _SectionTitle('Answers'),
              TextFormField(
                controller: _myAnswer,
                minLines: 1,
                maxLines: 4,
                maxLength: 2000,
                decoration: const InputDecoration(labelText: 'My answer (optional)', alignLabelWithHint: true),
                validator: (v) => Validators.length(v, label: 'Answer', max: 2000),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _correctAnswer,
                minLines: 1,
                maxLines: 4,
                maxLength: 2000,
                decoration: const InputDecoration(labelText: 'Correct answer', alignLabelWithHint: true),
                validator: (v) => Validators.length(v, label: 'Correct answer', min: 1, max: 2000),
              ),
              const _SectionTitle('Why did it happen?'),
              MistakeTypeSelector(
                initialValue: _type,
                onChanged: (t) => _type = t,
                validator: (v) => v == null ? 'Choose the type of mistake' : null,
              ),
              const _SectionTitle('How serious was it?'),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 1, label: Text('Minor')),
                  ButtonSegment(value: 2, label: Text('Medium')),
                  ButtonSegment(value: 3, label: Text('Serious')),
                ],
                selected: {_severity},
                onSelectionChanged: (s) => setState(() => _severity = s.first),
              ),
              const _SectionTitle('Notes'),
              TextFormField(
                controller: _fixNote,
                minLines: 2,
                maxLines: 5,
                maxLength: 1000,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'How to avoid it next time (optional)',
                  alignLabelWithHint: true,
                ),
                validator: (v) => Validators.length(v, label: 'Note', max: 1000),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _source,
                maxLength: 120,
                decoration: const InputDecoration(
                  labelText: 'Source (optional)',
                  hintText: 'e.g. 2023 past paper, Q4',
                  prefixIcon: Icon(Icons.source_outlined),
                ),
                validator: (v) => Validators.length(v, label: 'Source', max: 120),
              ),
              const SizedBox(height: 24),
              LoadingButton(label: vm.isEditing ? 'Save changes' : 'Save mistake', isLoading: vm.isSaving, onPressed: _save),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 10),
      child: Text(text, style: Theme.of(context).textTheme.titleSmall?.copyWith(color: Theme.of(context).colorScheme.primary)),
    );
  }
}
