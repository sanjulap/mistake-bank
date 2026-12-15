import '../data/models/enums.dart';
import '../data/models/mistake_query.dart';
import '../data/models/mistake_views.dart';
import '../data/models/review_attempt.dart';
import '../data/repositories/mistake_repository.dart';
import '../data/repositories/review_repository.dart';
import 'base_viewmodel.dart';

class RatedCard {
  const RatedCard(this.item, this.review);

  final MistakeListItem item;
  final ReviewAttempt review;
}

/// One review session over the mistakes that were due when it started
/// (optionally one subject's). Every rating is saved straight away, so
/// leaving early keeps what was done.
class ReviewSessionViewModel extends BaseViewModel {
  ReviewSessionViewModel({required this._mistakes, required this._reviews, this.subjectId});

  final MistakeRepository _mistakes;
  final ReviewRepository _reviews;
  final String? subjectId;

  List<MistakeListItem> _queue = const [];
  final List<RatedCard> _rated = [];
  int _index = 0;
  bool _isFlipped = false;
  bool _isLoading = true;
  bool _isSaving = false;

  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  bool get isFlipped => _isFlipped;
  bool get isEmpty => !_isLoading && _queue.isEmpty;
  bool get isFinished => !_isLoading && _queue.isNotEmpty && _index >= _queue.length;
  int get total => _queue.length;
  int get position => _index;
  double get progress => _queue.isEmpty ? 0 : _index / _queue.length;
  MistakeListItem? get current => _index < _queue.length ? _queue[_index] : null;
  bool get canUndo => _rated.isNotEmpty && !_isSaving;

  int count(ReviewResult result) => _rated.where((r) => r.review.result == result).length;

  /// Mistakes that reached "mastered" in this session.
  int get masteredCount => _rated
      .where((r) => r.review.statusAfter == MistakeStatus.mastered && r.review.statusBefore != MistakeStatus.mastered)
      .length;

  Future<void> load({DateTime? now}) async {
    _queue = await _mistakes.query(
      MistakeQuery(subjectId: subjectId, status: MistakeFilterStatus.due, sort: MistakeSort.nextReview),
      now: now,
    );
    _isLoading = false;
    notifyListeners();
  }

  void flip() {
    if (current == null || _isSaving) return;
    _isFlipped = !_isFlipped;
    notifyListeners();
  }

  /// Saves the rating for the current card and moves on. Returns an error
  /// message if the mistake could not be reviewed (e.g. deleted by a sync).
  Future<String?> rate(ReviewResult result) async {
    final item = current;
    if (item == null || !_isFlipped || _isSaving) return null;
    String? error;
    await _saving(() async {
      try {
        _rated.add(RatedCard(item, await _reviews.record(item.mistake.id, result)));
      } on ReviewException catch (e) {
        error = e.message;
      }
      _index++;
      _isFlipped = false;
    });
    return error;
  }

  /// Undoes the last rating and shows that card again, answer side up.
  Future<String?> undo() async {
    if (!canUndo) return null;
    final last = _rated.last;
    String? error;
    await _saving(() async {
      try {
        await _reviews.undo(last.review.id);
        _rated.removeLast();
        _index = _queue.indexOf(last.item);
        _isFlipped = true;
      } on ReviewException catch (e) {
        error = e.message;
      }
    });
    return error;
  }

  Future<void> _saving(Future<void> Function() action) async {
    _isSaving = true;
    notifyListeners();
    try {
      await action();
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }
}
