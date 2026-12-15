import '../data/models/insights_data.dart';
import '../data/models/subject.dart';
import '../data/repositories/stats_repository.dart';
import '../data/repositories/subject_repository.dart';
import 'base_viewmodel.dart';

class InsightsViewModel extends BaseViewModel {
  InsightsViewModel(this._stats, this._subjectRepository) {
    watch(_stats.changes, load);
  }

  final StatsRepository _stats;
  final SubjectRepository _subjectRepository;

  InsightsData _data = const InsightsData();
  List<Subject> _subjects = const [];
  String? _subjectId;
  bool _isLoading = true;

  InsightsData get data => _data;
  List<Subject> get subjects => _subjects;
  String? get subjectId => _subjectId;
  bool get isLoading => _isLoading;

  Future<void> load() async {
    _subjects = await _subjectRepository.getSubjects();
    // The chosen subject may have been deleted, here or by a sync.
    if (_subjectId != null && !_subjects.any((s) => s.id == _subjectId)) _subjectId = null;
    _data = await _stats.getInsights(subjectId: _subjectId);
    _isLoading = false;
    notifyListeners();
  }

  void setSubject(String? subjectId) {
    if (subjectId == _subjectId) return;
    _subjectId = subjectId;
    notifyListeners();
    load();
  }
}
