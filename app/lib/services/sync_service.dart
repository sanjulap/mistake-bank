import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../data/local/outbox_dao.dart';
import '../data/models/sync_models.dart';
import '../data/remote/sync_api.dart';
import '../data/repositories/sync_repository.dart';
import 'change_bus.dart';
import 'connectivity_service.dart';

enum SyncStatus { idle, syncing, offline, error }

/// Runs sync: push the outbox in order, then pull changes since the last pull.
///
/// Runs when the user signs in, when the connection comes back, a short
/// while after a local change, every few minutes, and on "Sync now".
class SyncService extends ChangeNotifier {
  SyncService({
    required this._repository,
    required this._api,
    required this._bus,
    required this._connectivity,
    this.changeDelay = const Duration(seconds: 2),
    this.interval = const Duration(minutes: 5),
  });

  final SyncRepository _repository;
  final SyncApi _api;
  final ChangeBus _bus;
  final ConnectivityService _connectivity;
  final Duration changeDelay;
  final Duration interval;

  SyncStatus _status = SyncStatus.idle;
  String? _message;
  DateTime? _lastSyncedAt;
  int _pendingCount = 0;
  int _failedCount = 0;
  int _conflictCount = 0;

  bool _active = false;
  bool _wasOnline = true;
  Future<SyncReport?>? _running;
  StreamSubscription<String>? _busSubscription;
  Timer? _changeTimer;
  Timer? _intervalTimer;

  SyncStatus get status => _status;
  String? get message => _message;
  DateTime? get lastSyncedAt => _lastSyncedAt;
  int get pendingCount => _pendingCount;
  int get failedCount => _failedCount;
  int get conflictCount => _conflictCount;
  int get issueCount => _failedCount + _conflictCount;
  bool get isSyncing => _status == SyncStatus.syncing;

  /// Starts automatic sync for the signed-in user.
  Future<void> start() async {
    if (_active) return;
    _active = true;
    _wasOnline = _connectivity.isOnline;
    _connectivity.addListener(_onConnectivityChanged);
    _busSubscription = _bus.changes.listen(_onLocalChange);
    _intervalTimer = Timer.periodic(interval, (_) => _autoSync());
    _lastSyncedAt = await _repository.lastSyncedAt();
    await refreshCounts();
    unawaited(_autoSync());
  }

  /// Stops automatic sync, e.g. on logout or when the session expires.
  void stop() {
    if (!_active) return;
    _active = false;
    _connectivity.removeListener(_onConnectivityChanged);
    _busSubscription?.cancel();
    _busSubscription = null;
    _changeTimer?.cancel();
    _intervalTimer?.cancel();
    _status = SyncStatus.idle;
    _message = null;
    _lastSyncedAt = null;
    _pendingCount = _failedCount = _conflictCount = 0;
    notifyListeners();
  }

  /// Sync started by the user. Entries that failed before are tried again.
  Future<SyncReport?> syncNow() async {
    if (!_active) return null;
    await _repository.clearFailures();
    return sync();
  }

  /// Runs one sync, or joins the one already running.
  Future<SyncReport?> sync() {
    if (!_active) return Future.value(null);
    return _running ??= _runOnce();
  }

  Future<SyncReport?> _runOnce() async {
    SyncReport? report;
    try {
      report = await _run();
    } finally {
      _running = null;
    }
    // Changes made while this run was busy are sent straight away. Only after
    // a successful run, so a server that is down doesn't cause a retry loop.
    if (_active && report != null && await _repository.sendableCount() > 0) unawaited(sync());
    return report;
  }

  Future<void> refreshCounts() async {
    _pendingCount = await _repository.pendingCount();
    _failedCount = await _repository.failedCount();
    _conflictCount = await _repository.conflictCount();
    notifyListeners();
  }

  Future<SyncReport?> _run() async {
    _status = SyncStatus.syncing;
    _message = null;
    notifyListeners();

    var sent = 0, conflicts = 0, failed = 0, dropped = 0, received = 0;
    try {
      // Push in queue order so parents are created before their children.
      OutboxEntry? entry;
      while (_active && (entry = await _repository.nextEntry()) != null) {
        final current = entry!;
        if (!SyncApi.canPush(current.entity)) {
          await _repository.markFailed(current, 'Not supported yet');
          failed++;
          continue;
        }
        try {
          final server = await _api.push(current);
          await _repository.markSent(current, server);
          sent++;
        } on AppException catch (e) {
          if (_stopsSync(e)) rethrow;
          final isReview = current.entity == OutboxEntity.review;
          if (isReview && current.operation == OutboxOperation.create && e.statusCode == 404) {
            // The mistake was deleted on the server, so the review has nothing to apply to.
            await _repository.dropReview(current);
            dropped++;
          } else if (isReview && current.operation == OutboxOperation.delete && e.statusCode == 409) {
            await _restoreReviews(current);
            dropped++;
          } else if (e.isConflict) {
            final kept = await _repository.recordConflict(current, e.serverCopy!);
            kept ? conflicts++ : dropped++;
          } else if (current.operation == OutboxOperation.delete && e.statusCode == 404) {
            // Already gone on the server, which is what the delete wanted.
            await _repository.markSent(current, const {});
            sent++;
          } else {
            await _repository.markFailed(current, e.message);
            failed++;
          }
        }
      }

      if (_active) {
        final changes = await _api.changes(await _repository.lastPulledAt());
        received = await _repository.applyChanges(changes);
        _lastSyncedAt = DateTime.now().toUtc();
        await _repository.setLastSyncedAt(_lastSyncedAt!);
      }

      _status = SyncStatus.idle;
      _message = _describe(dropped);
      return SyncReport(sent: sent, received: received, conflicts: conflicts, failed: failed, droppedEdits: dropped);
    } on AppException catch (e) {
      if (e.isNetwork) {
        _status = SyncStatus.offline;
        _message = 'Offline. Changes are saved on this device and will sync later.';
      } else if (e.isUnauthorized) {
        _status = SyncStatus.idle;
        _message = null;
      } else {
        _status = SyncStatus.error;
        _message = 'Sync failed: ${e.message}';
      }
      return null;
    } finally {
      if (_active) await refreshCounts();
    }
  }

  /// An undo the server refused (reviewed again elsewhere): the server's reviews win.
  Future<void> _restoreReviews(OutboxEntry entry) async {
    final mistakeId = entry.payload?['mistakeId'] as String?;
    Map<String, dynamic>? mistake;
    var reviews = const <Map<String, dynamic>>[];
    if (mistakeId != null) {
      try {
        mistake = await _api.fetch(OutboxEntity.mistake, mistakeId);
        reviews = await _api.reviewsOf(mistakeId);
      } on AppException catch (e) {
        if (e.statusCode != 404) rethrow;
        mistake = null;
      }
    }
    await _repository.restoreReviews(entry, mistake, reviews);
  }

  /// Errors that affect every request, not just this entry: stop and retry later.
  bool _stopsSync(AppException e) => e.isNetwork || e.isUnauthorized || (e.statusCode ?? 0) >= 500;

  String? _describe(int dropped) {
    if (dropped == 0) return null;
    return dropped == 1
        ? '1 change was discarded because the item was changed or deleted on another device.'
        : '$dropped changes were discarded because the items were changed or deleted on another device.';
  }

  void _onLocalChange(String table) {
    unawaited(refreshCounts());
    // Pushes local edits soon after they happen. Only entries that can be sent
    // count, so failed entries don't start a sync on every change.
    _changeTimer?.cancel();
    // A change made during a sync is picked up when that sync finishes.
    _changeTimer = Timer(changeDelay, () async {
      if (!_active || isSyncing) return;
      if (await _repository.sendableCount() > 0) unawaited(_autoSync());
    });
  }

  void _onConnectivityChanged() {
    final online = _connectivity.isOnline;
    if (online && !_wasOnline) unawaited(_autoSync());
    if (!online && _status != SyncStatus.syncing) {
      _status = SyncStatus.offline;
      _message = 'Offline. Changes are saved on this device and will sync later.';
      notifyListeners();
    }
    _wasOnline = online;
  }

  Future<void> _autoSync() async {
    if (!_active || !_connectivity.isOnline) return;
    await sync();
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}
