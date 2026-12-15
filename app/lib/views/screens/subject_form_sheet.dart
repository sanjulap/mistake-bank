import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/formatters.dart';
import '../../core/utils/validators.dart';
import '../../data/models/subject.dart';
import '../../data/repositories/subject_repository.dart';
import '../../viewmodels/subject_form_viewmodel.dart';
import '../widgets/color_swatch_picker.dart';
import '../widgets/loading_button.dart';
import '../widgets/message_banner.dart';

/// Opens the add/edit subject form. Returns the saved subject, or null if cancelled.
Future<Subject?> showSubjectForm(BuildContext context, {Subject? subject}) {
  return showModalBottomSheet<Subject>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => ChangeNotifierProvider(
      create: (_) => SubjectFormViewModel(context.read<SubjectRepository>(), original: subject),
      child: const _SubjectForm(),
    ),
  );
}

class _SubjectForm extends StatefulWidget {
  const _SubjectForm();

  @override
  State<_SubjectForm> createState() => _SubjectFormState();
}

class _SubjectFormState extends State<_SubjectForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name =
      TextEditingController(text: context.read<SubjectFormViewModel>().original?.name ?? '');

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickExamDate(SubjectFormViewModel vm) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: vm.examDate ?? today.add(const Duration(days: 30)),
      firstDate: today.subtract(const Duration(days: 365)),
      lastDate: today.add(const Duration(days: 365 * 5)),
      helpText: 'Exam date',
    );
    if (picked != null) vm.setExamDate(picked);
  }

  Future<void> _save() async {
    final vm = context.read<SubjectFormViewModel>();
    vm.clearNameError();
    if (!_formKey.currentState!.validate()) return;
    final saved = await vm.save(_name.text);
    if (!mounted) return;
    if (saved != null) {
      Navigator.pop(context, saved);
    } else {
      _formKey.currentState!.validate();
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SubjectFormViewModel>();
    final theme = Theme.of(context);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(vm.isEditing ? 'Edit subject' : 'New subject', style: theme.textTheme.titleLarge),
              const SizedBox(height: 20),
              if (vm.errorMessage != null) ...[
                MessageBanner(message: vm.errorMessage!),
                const SizedBox(height: 16),
              ],
              TextFormField(
                controller: _name,
                autofocus: !vm.isEditing,
                maxLength: 40,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Subject name', prefixIcon: Icon(Icons.folder_outlined)),
                validator: (v) => Validators.length(v, label: 'Name', min: 2, max: 40) ?? vm.nameError,
              ),
              const SizedBox(height: 12),
              Text('Colour', style: theme.textTheme.titleSmall),
              const SizedBox(height: 10),
              ColorSwatchPicker(
                colors: SubjectFormViewModel.defaultColors,
                selected: vm.colorHex,
                onSelected: vm.setColor,
              ),
              const SizedBox(height: 20),
              Text('Exam date (optional)', style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickExamDate(vm),
                      icon: const Icon(Icons.event_outlined),
                      label: Text(vm.examDate == null ? 'Set exam date' : formatDate(vm.examDate!)),
                    ),
                  ),
                  if (vm.examDate != null)
                    IconButton(
                      tooltip: 'Remove exam date',
                      onPressed: () => vm.setExamDate(null),
                      icon: const Icon(Icons.close),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              LoadingButton(label: vm.isEditing ? 'Save changes' : 'Add subject', isLoading: vm.isSaving, onPressed: _save),
            ],
          ),
        ),
      ),
    );
  }
}
