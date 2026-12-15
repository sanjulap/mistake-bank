import 'dart:async';

import '../data/models/enums.dart';
import '../data/models/mistake_query.dart';
import '../data/models/mistake_views.dart';
import '../data/models/subject.dart';
import '../data/repositories/mistake_repository.dart';
import '../data/repositories/subject_repository.dart';
import 'base_viewmodel.dart';

class MistakeListViewModel extends BaseViewModel {
  MistakeListViewModel(this._mistakes, this._subjectRepository, {String? subjectId, String? topicId})
      : _query = MistakeQuery(subjectId: subjectId, topicId: topicId) {
    watch(_mistakes.changes, load);
  }

  static const Duration _searchDelay = Duration(milliseconds: 300);

  final MistakeRepository _mistakes;
  final SubjectRepository _subjectRepository;

  MistakeQuery _query;
  List<MistakeListItem> _items = const [];
  List<Subject> _subjects = const [];
  bool _isLoading = true;
  Timer? _searchTimer;

  MistakeQuery get query => _query;
  List<MistakeListItem> get items => _items;
  List<Subject> get subjects => _subjects;
  bool get isLoading => _isLoading;
  bool get hasSubjects => _subjects.isNotEmpty;

  Future<void> load() async {
    final results = await Future.wait([_mistakes.query(_query), _subjectRepository.getSubjects()]);
    _items = results[0] as List<MistakeListItem>;
    _subjects = results[1] as List<Subject>;
    _isLoading = false;
    notifyListeners();
  }

  void setSearch(String text) {
    _searchTimer?.cancel();
    _searchTimer = Timer(_searchDelay, () => _apply(_query.copyWith(search: text)));
  }

  void setStatus(MistakeFilterStatus status) => _apply(_query.copyWith(status: status));

  void setSort(MistakeSort sort) => _apply(_query.copyWith(sort: sort));

  void setType(MistakeType? type) => _apply(_query.copyWith(type: type, clearType: type == null));

  void setSubject(String? subjectId) =>
      _apply(_query.copyWith(subjectId: subjectId, clearSubject: subjectId == null));

  /// Resets the filters. A list opened for one subject or topic keeps that scope.
  void clearFilters({bool keepScope = false}) => _apply(MistakeQuery(
        subjectId: keepScope ? _query.subjectId : null,
        topicId: keepScope ? _query.topicId : null,
        search: _query.search,
        sort: _query.sort,
      ));

  void _apply(MistakeQuery query) {
    _query = query;
    notifyListeners();
    load();
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    super.dispose();
  }
}
