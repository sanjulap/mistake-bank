import '../core/errors/app_exception.dart';
import '../data/models/subject_summary.dart';
import '../data/models/topic.dart';
import '../data/repositories/subject_repository.dart';
import 'base_viewmodel.dart';

class SubjectDetailViewModel extends BaseViewModel {
  SubjectDetailViewModel(this._repository, this.subjectId) {
    watch(_repository.changes, load);
  }

  final SubjectRepository _repository;
  final String subjectId;

  SubjectSummary? _summary;
  List<TopicSummary> _topics = const [];
  bool _isLoading = true;

  SubjectSummary? get summary => _summary;
  List<TopicSummary> get topics => _topics;
  bool get isLoading => _isLoading;

  /// True once loading finished and the subject no longer exists (e.g. deleted).
  bool get isMissing => !_isLoading && _summary == null;

  Future<void> load() async {
    final summaries = await _repository.getSummaries();
    _summary = summaries.where((s) => s.subject.id == subjectId).firstOrNull;
    _topics = _summary == null ? const [] : await _repository.getTopics(subjectId);
    _isLoading = false;
    notifyListeners();
  }

  /// Returns an error message to show under the name field, or null on success.
  Future<String?> addTopic(String name) => _guard(() => _repository.createTopic(subjectId, name));

  Future<String?> renameTopic(Topic topic, String name) => _guard(() => _repository.renameTopic(topic, name));

  Future<void> deleteTopic(Topic topic) => _repository.deleteTopic(topic.id);

  Future<void> deleteSubject() => _repository.deleteSubject(subjectId);

  Future<String?> _guard(Future<Object?> Function() action) async {
    try {
      await action();
      return null;
    } on AppException catch (e) {
      return e.message;
    }
  }
}
