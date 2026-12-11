import '../core/errors/app_exception.dart';
import '../data/models/subject.dart';
import '../data/repositories/subject_repository.dart';
import 'base_viewmodel.dart';

class SubjectFormViewModel extends BaseViewModel {
  SubjectFormViewModel(this._repository, {this.original})
      : colorHex = original?.colorHex ?? defaultColors.first,
        examDate = original?.examDate?.toLocal();

  static const List<String> defaultColors = [
    '#3F51B5', '#E91E63', '#009688', '#FF9800', '#9C27B0',
    '#2196F3', '#4CAF50', '#F44336', '#795548', '#607D8B',
  ];

  final SubjectRepository _repository;
  final Subject? original;

  String colorHex;
  DateTime? examDate;
  bool _isSaving = false;
  String? _nameError;
  String? _errorMessage;

  bool get isEditing => original != null;
  bool get isSaving => _isSaving;
  String? get nameError => _nameError;
  String? get errorMessage => _errorMessage;

  void setColor(String hex) {
    colorHex = hex;
    notifyListeners();
  }

  void setExamDate(DateTime? date) {
    examDate = date;
    notifyListeners();
  }

  void clearNameError() {
    if (_nameError == null) return;
    _nameError = null;
    notifyListeners();
  }

  Future<Subject?> save(String name) async {
    _isSaving = true;
    _nameError = null;
    _errorMessage = null;
    notifyListeners();
    try {
      final current = original;
      return current == null
          ? await _repository.createSubject(name: name, colorHex: colorHex, examDate: examDate)
          : await _repository.updateSubject(current, name: name, colorHex: colorHex, examDate: examDate);
    } on AppException catch (e) {
      if (e.isDuplicate) {
        _nameError = e.message;
      } else {
        _errorMessage = e.message;
      }
      return null;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }
}
