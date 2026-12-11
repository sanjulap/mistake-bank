import '../data/models/mistake_views.dart';
import '../data/repositories/mistake_repository.dart';
import 'base_viewmodel.dart';

class MistakeDetailViewModel extends BaseViewModel {
  MistakeDetailViewModel(this._repository, this.mistakeId) {
    watch(_repository.changes, load);
  }

  final MistakeRepository _repository;
  final String mistakeId;

  MistakeDetail? _detail;
  bool _isLoading = true;

  MistakeDetail? get detail => _detail;
  bool get isLoading => _isLoading;
  bool get isMissing => !_isLoading && _detail == null;

  Future<void> load() async {
    _detail = await _repository.getDetail(mistakeId);
    _isLoading = false;
    notifyListeners();
  }

  Future<void> toggleMastered() async {
    final mistake = _detail?.mistake;
    if (mistake == null) return;
    await _repository.setMastered(mistake, !mistake.isMastered);
  }

  Future<void> delete() => _repository.delete(mistakeId);
}
