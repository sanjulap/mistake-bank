import '../core/errors/app_exception.dart';
import '../data/models/mistake.dart';
import '../data/models/mistake_views.dart';
import '../data/models/subject.dart';
import '../data/models/subject_summary.dart';
import '../data/repositories/mistake_repository.dart';
import '../data/repositories/subject_repository.dart';
import 'base_viewmodel.dart';

class MistakeFormViewModel extends BaseViewModel {
  MistakeFormViewModel(this._mistakes, this._subjects, {this.original, String? initialSubjectId})
      : _subjectId = original?.subjectId ?? initialSubjectId,
        _topicId = original?.topicId;

  final MistakeRepository _mistakes;
  final SubjectRepository _subjects;

  /// The mistake being edited, or null when adding a new one.
  final Mistake? original;

  List<Subject> _subjectList = const [];
  List<TopicSummary> _topics = const [];
  String? _subjectId;
  String? _topicId;
  bool _isLoading = true;
  bool _isSaving = false;
  String? _errorMessage;

  bool get isEditing => original != null;
  List<Subject> get subjects => _subjectList;
  List<TopicSummary> get topics => _topics;
  String? get subjectId => _subjectId;
  String? get topicId => _topicId;
  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  String? get errorMessage => _errorMessage;

  Future<void> load() async {
    _subjectList = await _subjects.getSubjects();
    if (_subjectId != null && !_subjectList.any((s) => s.id == _subjectId)) _subjectId = null;
    _subjectId ??= _subjectList.length == 1 ? _subjectList.first.id : null;
    await _loadTopics();
    _isLoading = false;
    notifyListeners();
  }

  Future<void> selectSubject(String? id) async {
    if (id == _subjectId) return;
    _subjectId = id;
    _topicId = null;
    await _loadTopics();
    notifyListeners();
  }

  void selectTopic(String? id) {
    _topicId = id;
    notifyListeners();
  }

  /// Adds a topic from inside the form and selects it. Returns an error message or null.
  Future<String?> addTopic(String name) async {
    final subjectId = _subjectId;
    if (subjectId == null) return 'Choose a subject first';
    try {
      final topic = await _subjects.createTopic(subjectId, name);
      await _loadTopics();
      _topicId = topic.id;
      notifyListeners();
      return null;
    } on AppException catch (e) {
      return e.message;
    }
  }

  Future<Mistake?> save(MistakeInput input) async {
    _isSaving = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final current = original;
      return current == null ? await _mistakes.create(input) : await _mistakes.update(current, input);
    } on Exception catch (e) {
      _errorMessage = e is AppException ? e.message : 'Could not save the mistake.';
      return null;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  Future<void> _loadTopics() async {
    final id = _subjectId;
    _topics = id == null ? const [] : await _subjects.getTopics(id);
    if (_topicId != null && !_topics.any((t) => t.topic.id == _topicId)) _topicId = null;
  }
}
