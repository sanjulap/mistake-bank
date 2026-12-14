import '../core/errors/app_exception.dart';
import '../data/local/outbox_dao.dart';
import '../data/models/sync_models.dart';
import '../data/remote/sync_api.dart';
import '../data/repositories/mistake_repository.dart';
import '../data/repositories/review_repository.dart';
import '../data/repositories/subject_repository.dart';
import '../data/repositories/sync_repository.dart';
import '../services/change_bus.dart';
import '../services/sync_service.dart';
import 'base_viewmodel.dart';

class SyncIssuesViewModel extends BaseViewModel {
  SyncIssuesViewModel({
    required this._repository,
    required this._api,
    required this._subjects,
    required this._mistakes,
    required this._reviews,
    required this._sync,
    required ChangeBus bus,
  }) {
    watch(bus.changes, load);
  }

  final SyncRepository _repository;
  final SyncApi _api;
  final SubjectRepository _subjects;
  final MistakeRepository _mistakes;
  final ReviewRepository _reviews;
  final SyncService _sync;

  List<SyncConflict> _conflicts = const [];
  List<SyncIssue> _issues = const [];
  bool _isLoading = true;
  final Set<String> _busy = {};

  List<SyncConflict> get conflicts => _conflicts;
  List<SyncIssue> get issues => _issues;
  bool get isLoading => _isLoading;
  bool get isEmpty => !_isLoading && _conflicts.isEmpty && _issues.isEmpty;

  bool isBusy(String key) => _busy.contains(key);

  Future<void> load() async {
    _conflicts = await _repository.getConflicts();
    _issues = await _repository.getIssues();
    _isLoading = false;
    notifyListeners();
  }

  Future<void> keepLocal(SyncConflict conflict) =>
      _withBusy('c${conflict.id}', () async {
        await _repository.keepLocal(conflict);
        await _sync.sync();
      });

  Future<void> useServer(SyncConflict conflict) =>
      _withBusy('c${conflict.id}', () => _repository.useServer(conflict));

  Future<void> retryAll() => _sync.syncNow();

  /// Drops a change the server refused. A new record is removed; an edit or
  /// delete is undone by restoring the server's copy. Returns an error message on failure.
  Future<String?> discard(SyncIssue issue) async {
    final entry = issue.entry;
    String? error;
    await _withBusy('i${entry.seq}', () async {
      if (entry.operation == OutboxOperation.create) {
        await _deleteUnsent(entry);
        return;
      }
      try {
        if (entry.entity == OutboxEntity.review) {
          await _restoreReview(entry);
          return;
        }
        final server = await _api.fetch(entry.entity, entry.entityId);
        await _repository.replaceWithServer(entry.entity, entry.entityId, server);
      } on AppException catch (e) {
        if (e.statusCode == 404) {
          await _repository.replaceWithServer(entry.entity, entry.entityId, null);
        } else {
          error = e.isNetwork ? 'You need to be online to undo this change.' : e.message;
        }
      }
    });
    return error;
  }

  // The repositories remove a record that was never sent, together with its queued writes.
  Future<void> _deleteUnsent(OutboxEntry entry) => switch (entry.entity) {
        OutboxEntity.subject => _subjects.deleteSubject(entry.entityId),
        OutboxEntity.topic => _subjects.deleteTopic(entry.entityId),
        OutboxEntity.mistake => _mistakes.delete(entry.entityId),
        OutboxEntity.review => _undoUnsentReview(entry),
        _ => _repository.removeEntry(entry),
      };

  Future<void> _undoUnsentReview(OutboxEntry entry) async {
    try {
      await _reviews.undo(entry.entityId);
    } on ReviewException {
      await _repository.removeEntry(entry);
    }
  }

  /// A refused undo is dropped by taking the review and schedule from the server.
  Future<void> _restoreReview(OutboxEntry entry) async {
    final mistakeId = entry.payload?['mistakeId'] as String;
    try {
      final mistake = await _api.fetch(OutboxEntity.mistake, mistakeId);
      await _repository.restoreReviews(entry, mistake, await _api.reviewsOf(mistakeId));
    } on AppException catch (e) {
      if (e.statusCode != 404) rethrow;
      await _repository.restoreReviews(entry, null, const []);
    }
  }

  Future<void> _withBusy(String key, Future<void> Function() action) async {
    _busy.add(key);
    notifyListeners();
    try {
      await action();
    } finally {
      _busy.remove(key);
      notifyListeners();
    }
  }
}
