import '../data/models/subject_summary.dart';
import '../data/repositories/subject_repository.dart';
import 'base_viewmodel.dart';

class SubjectsViewModel extends BaseViewModel {
  SubjectsViewModel(this._repository) {
    watch(_repository.changes, load);
  }

  final SubjectRepository _repository;

  List<SubjectSummary> _subjects = const [];
  bool _isLoading = true;

  List<SubjectSummary> get subjects => _subjects;
  bool get isLoading => _isLoading;
  bool get isEmpty => !_isLoading && _subjects.isEmpty;

  Future<void> load() async {
    _subjects = await _repository.getSummaries();
    _isLoading = false;
    notifyListeners();
  }
}
