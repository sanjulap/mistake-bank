import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../core/utils/formatters.dart';
import '../../core/utils/json_utils.dart';
import '../../services/change_bus.dart';
import '../local/app_database.dart';
import '../local/outbox_dao.dart';
import '../models/enums.dart';
import '../models/mistake.dart';
import '../models/review_attempt.dart';
import '../models/subject.dart';
import '../models/sync_models.dart';
import '../models/topic.dart';

/// How each synced entity maps between server JSON, the local row and the push payload.
class _EntitySpec {
  const _EntitySpec(this.table, this.rowFromServer, this.payloadFromRow, this.titleField);

  final String table;
  final Map<String, Object?> Function(Map<String, dynamic> json) rowFromServer;
  final Map<String, dynamic> Function(Map<String, Object?> row)? payloadFromRow;
  final String? titleField;
}

final Map<String, _EntitySpec> _specs = {
  OutboxEntity.subject: _EntitySpec(
    AppDatabase.subjects,
    (j) => Subject.fromJson(j).toMap(),
    (r) => Subject.fromMap(r).toJson(),
    'name',
  ),
  OutboxEntity.topic: _EntitySpec(
    AppDatabase.topics,
    (j) => Topic.fromJson(j).toMap(),
    (r) => Topic.fromMap(r).toJson(),
    'name',
  ),
  OutboxEntity.mistake: _EntitySpec(
    AppDatabase.mistakes,
    (j) => Mistake.fromJson(j).toMap(),
    (r) => Mistake.fromMap(r).toJson(),
    'title',
  ),
  OutboxEntity.review: _EntitySpec(
    AppDatabase.reviews,
    (j) => ReviewAttempt.fromJson(j).toMap(),
    null,
    null,
  ),
};

/// Local side of sync: reads the outbox, applies server replies and pulled
/// changes, and stores conflicts until the user resolves them.
class SyncRepository {
  SyncRepository({required AppDatabase database, required this._bus, this._outbox = const OutboxDao()})
      : _database = database,
        _db = database.db;

  final AppDatabase _database;
  final Database _db;
  final ChangeBus _bus;
  final OutboxDao _outbox;

  static const _lastPulledKey = 'lastPulledAt';
  static const _lastSyncedKey = 'lastSyncedAt';

  _EntitySpec _spec(String entity) => _specs[entity]!;

  Future<OutboxEntry?> nextEntry() => _outbox.nextSendable(_db);

  Future<int> pendingCount() => _outbox.count(_db);

  Future<int> sendableCount() => _outbox.sendableCount(_db);

  Future<int> failedCount() => _outbox.failedCount(_db);

  Future<int> conflictCount() async =>
      Sqflite.firstIntValue(await _db.rawQuery('SELECT COUNT(*) FROM ${AppDatabase.conflicts}')) ?? 0;

  Future<DateTime?> lastPulledAt() async => _parse(await _database.getMeta(_lastPulledKey));

  Future<DateTime?> lastSyncedAt() async => _parse(await _database.getMeta(_lastSyncedKey));

  Future<void> setLastSyncedAt(DateTime value) => _database.setMeta(_lastSyncedKey, value.toUtc().toIso8601String());

  /// Applies the server's reply to a successful push of [sent].
  Future<void> markSent(OutboxEntry sent, Map<String, dynamic> server) async {
    if (sent.entity == OutboxEntity.review) return _markReviewSent(sent, server);
    final spec = _spec(sent.entity);

    await _db.transaction((tx) async {
      final current = await _outbox.bySeq(tx, sent.seq);

      if (sent.operation == OutboxOperation.delete) {
        if (current != null) await _outbox.remove(tx, sent.seq);
        await tx.delete(spec.table, where: 'id = ? AND isDeleted = 1', whereArgs: [sent.entityId]);
        return;
      }

      final serverVersion = server['version'] as int;

      if (current == null) {
        // Deleted on this device while the request was in flight. If the record
        // was only just created, the local delete queued nothing, so the server
        // copy has to be deleted now or the next pull would bring it back.
        final pending = await _outbox.pendingFor(tx, sent.entity, sent.entityId);
        final exists = await _exists(tx, spec.table, sent.entityId);
        if (!exists && pending.isEmpty) await _outbox.addDelete(tx, sent.entity, sent.entityId);
        return;
      }

      if (current.payloadJson != sent.payloadJson) {
        // Edited while in flight: keep the newer content and send it as an
        // update of the version the server just returned.
        await _outbox.rebase(tx, sent.seq, serverVersion);
        await tx.update(spec.table, {'version': serverVersion}, where: 'id = ?', whereArgs: [sent.entityId]);
        return;
      }

      await _outbox.remove(tx, sent.seq);
      await tx.insert(spec.table, spec.rowFromServer(server), conflictAlgorithm: ConflictAlgorithm.replace);
    });
    _bus.notify(spec.table);
  }

  /// Stores a 409 conflict for the user to resolve. Returns false when the
  /// record was deleted on the server; the delete wins and the local copy is removed.
  Future<bool> recordConflict(OutboxEntry entry, Map<String, dynamic> server) async {
    final spec = _spec(entry.entity);
    var kept = true;

    await _db.transaction((tx) async {
      await _outbox.remove(tx, entry.seq);
      if (server['isDeleted'] == true) {
        kept = false;
        await _removeLocal(tx, entry.entity, entry.entityId);
        return;
      }
      await _saveConflict(tx, entry.entity, entry.entityId, entry.payloadJson ?? '{}', server);
    });
    _bus.notify(spec.table);
    _bus.notify(AppDatabase.conflicts);
    return kept;
  }

  /// [server] is `{review, mistake}` for a create, or empty for an undo that was already applied.
  Future<void> _markReviewSent(OutboxEntry sent, Map<String, dynamic> server) async {
    await _db.transaction((tx) async {
      final current = await _outbox.bySeq(tx, sent.seq);
      if (current != null) await _outbox.remove(tx, sent.seq);

      if (sent.operation == OutboxOperation.delete) {
        await tx.delete(AppDatabase.reviews, where: 'id = ? AND isDeleted = 1', whereArgs: [sent.entityId]);
      } else if (current == null) {
        // Undone on this device while being sent: the server has the review
        // now, so the undo has to be sent as well.
        final exists = await _exists(tx, AppDatabase.reviews, sent.entityId);
        final pending = await _outbox.pendingFor(tx, sent.entity, sent.entityId);
        if (!exists && pending.isEmpty) {
          await _outbox.addDelete(tx, sent.entity, sent.entityId, payload: {'mistakeId': sent.payload?['mistakeId']});
        }
        return;
      } else if (server['review'] is Map) {
        await tx.insert(
          AppDatabase.reviews,
          _spec(OutboxEntity.review).rowFromServer(Map<String, dynamic>.from(server['review'] as Map)),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      if (server['mistake'] is Map) {
        await _applyReviewedMistake(tx, Map<String, dynamic>.from(server['mistake'] as Map));
      }
    });
    _bus.notify(AppDatabase.reviews);
    _bus.notify(AppDatabase.mistakes);
  }

  /// Saves the server's copy of a mistake after one of its reviews was sent.
  /// While more reviews of it are queued, the local schedule is already ahead,
  /// so it is left alone. With an edit queued, only the schedule is taken.
  Future<void> _applyReviewedMistake(DatabaseExecutor tx, Map<String, dynamic> json) async {
    final id = json['id'] as String;
    if ((await _outbox.mistakesWithPendingReviews(tx)).contains(id)) return;
    final local = await tx.query(AppDatabase.mistakes, columns: ['id'], where: 'id = ?', whereArgs: [id], limit: 1);
    if (local.isEmpty) return;

    final server = Mistake.fromJson(json);
    final hasEdits = (await _outbox.pendingFor(tx, OutboxEntity.mistake, id)).isNotEmpty ||
        ((await _conflictIds(tx))[OutboxEntity.mistake]?.contains(id) ?? false);
    if (hasEdits) {
      await tx.update(AppDatabase.mistakes, _schedule(server), where: 'id = ?', whereArgs: [id]);
    } else {
      await tx.insert(AppDatabase.mistakes, server.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  Map<String, Object?> _schedule(Mistake m) => {
        'box': m.box,
        'status': m.status.name,
        'nextReviewAt': dateToMillis(m.nextReviewAt),
        'lastReviewedAt': dateToMillis(m.lastReviewedAt),
        'reviewCount': m.reviewCount,
      };

  /// Drops a review whose mistake no longer exists on the server.
  Future<void> dropReview(OutboxEntry entry) async {
    await _db.transaction((tx) async {
      await _outbox.remove(tx, entry.seq);
      await tx.delete(AppDatabase.reviews, where: 'id = ?', whereArgs: [entry.entityId]);
    });
    _bus.notify(AppDatabase.reviews);
  }

  /// The server refused an undo because the mistake was reviewed again on
  /// another device. Its reviews and schedule are taken from the server.
  /// A null [mistake] means it was deleted there.
  Future<void> restoreReviews(OutboxEntry entry, Map<String, dynamic>? mistake, List<Map<String, dynamic>> reviews) async {
    await _db.transaction((tx) async {
      await _outbox.remove(tx, entry.seq);
      if (mistake == null) {
        await tx.delete(AppDatabase.reviews, where: 'id = ?', whereArgs: [entry.entityId]);
        return;
      }
      final pending = (await _outbox.pendingIds(tx))[OutboxEntity.review] ?? const <String>{};
      for (final json in reviews) {
        if (pending.contains(json['id'])) continue;
        await tx.insert(
          AppDatabase.reviews,
          _spec(OutboxEntity.review).rowFromServer(json),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await _applyReviewedMistake(tx, mistake);
    });
    _bus.notify(AppDatabase.reviews);
    _bus.notify(AppDatabase.mistakes);
  }

  Future<void> markFailed(OutboxEntry entry, String message) async {
    await _outbox.markFailed(_db, entry.seq, message);
    _bus.notify(AppDatabase.outbox);
  }

  /// Lets failed entries be sent again (used by a manual "Sync now").
  Future<void> clearFailures() => _outbox.clearFailures(_db);

  /// Saves pulled records. Records with local changes waiting to be pushed are
  /// skipped: the push decides what happens to them. Returns the number applied.
  Future<int> applyChanges(SyncChanges changes) async {
    final touched = <String>{};
    var applied = 0;

    await _db.transaction((tx) async {
      final pending = await _outbox.pendingIds(tx);
      final conflicted = await _conflictIds(tx);
      final reviewed = await _outbox.mistakesWithPendingReviews(tx);

      for (final MapEntry(key: entity, value: records) in changes.byEntity.entries) {
        final spec = _spec(entity);
        for (final json in records) {
          final id = json['id'] as String;
          final deleted = json['isDeleted'] == true;

          if (conflicted[entity]?.contains(id) ?? false) {
            // Keep the user's copy until they choose; compare it with the newest server copy.
            if (deleted) {
              await _removeLocal(tx, entity, id);
            } else {
              await tx.update(
                AppDatabase.conflicts,
                {'serverData': jsonEncode(json)},
                where: 'entity = ? AND entityId = ?',
                whereArgs: [entity, id],
              );
            }
            touched.add(AppDatabase.conflicts);
            continue;
          }
          if (pending[entity]?.contains(id) ?? false) continue;

          if (deleted) {
            await tx.delete(spec.table, where: 'id = ?', whereArgs: [id]);
          } else if (entity == OutboxEntity.mistake && reviewed.contains(id)) {
            // Take edits made elsewhere but keep the schedule from the reviews
            // still waiting to be sent; their reply brings the server's schedule.
            final local = await tx.query(spec.table, where: 'id = ?', whereArgs: [id], limit: 1);
            final row = spec.rowFromServer(json);
            if (local.isNotEmpty) row.addAll(_schedule(Mistake.fromMap(local.first)));
            await tx.insert(spec.table, row, conflictAlgorithm: ConflictAlgorithm.replace);
          } else {
            await tx.insert(spec.table, spec.rowFromServer(json), conflictAlgorithm: ConflictAlgorithm.replace);
          }
          touched.add(spec.table);
          applied++;
        }
      }

      await tx.insert(
        AppDatabase.syncMeta,
        {'key': _lastPulledKey, 'value': changes.serverTime.toUtc().toIso8601String()},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });

    touched.forEach(_bus.notify);
    return applied;
  }

  Future<List<SyncConflict>> getConflicts() async {
    final rows = await _db.query(AppDatabase.conflicts, orderBy: 'createdAt');
    final result = <SyncConflict>[];
    for (final r in rows) {
      final entity = r['entity'] as String;
      final local = jsonDecode(r['localData'] as String) as Map<String, dynamic>;
      final server = jsonDecode(r['serverData'] as String) as Map<String, dynamic>;
      final titleField = _specs[entity]?.titleField;
      result.add(SyncConflict(
        id: r['id'] as int,
        entity: entity,
        entityId: r['entityId'] as String,
        local: local,
        server: server,
        createdAt: dateFromMillis(r['createdAt'])!,
        title: (local[titleField] ?? server[titleField] ?? '').toString(),
        diffs: await _diffs(entity, local, server),
      ));
    }
    return result;
  }

  /// Resolves a conflict with this device's version: it is queued again as an
  /// update of the server's current version.
  Future<void> keepLocal(SyncConflict conflict) async {
    final spec = _spec(conflict.entity);
    await _db.transaction((tx) async {
      await tx.delete(AppDatabase.conflicts, where: 'id = ?', whereArgs: [conflict.id]);
      final rows = await tx.query(spec.table, where: 'id = ? AND isDeleted = 0', whereArgs: [conflict.entityId]);
      if (rows.isEmpty) return;

      await tx.update(spec.table, {'version': conflict.serverVersion}, where: 'id = ?', whereArgs: [conflict.entityId]);
      final row = {...rows.first, 'version': conflict.serverVersion};
      await _outbox.discard(tx, conflict.entity, [conflict.entityId]);
      await _outbox.addUpdate(tx, conflict.entity, conflict.entityId, spec.payloadFromRow!(row), conflict.serverVersion);
    });
    _bus.notify(spec.table);
    _bus.notify(AppDatabase.conflicts);
  }

  /// Resolves a conflict with the server's version, dropping the local edit.
  Future<void> useServer(SyncConflict conflict) async {
    await _db.transaction((tx) async {
      await tx.delete(AppDatabase.conflicts, where: 'id = ?', whereArgs: [conflict.id]);
    });
    await replaceWithServer(conflict.entity, conflict.entityId, conflict.server);
    _bus.notify(AppDatabase.conflicts);
  }

  /// Overwrites the local record with the server copy and drops its queued
  /// writes. A null [server] means the record no longer exists there.
  Future<void> replaceWithServer(String entity, String id, Map<String, dynamic>? server) async {
    final spec = _spec(entity);
    await _db.transaction((tx) async {
      await _outbox.discard(tx, entity, [id]);
      if (server == null || server['isDeleted'] == true) {
        await _removeLocal(tx, entity, id);
      } else {
        await tx.insert(spec.table, spec.rowFromServer(server), conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
    _bus.notify(spec.table);
    _bus.notify(AppDatabase.outbox);
  }

  Future<void> removeEntry(OutboxEntry entry) async {
    await _db.transaction((tx) async {
      await _outbox.remove(tx, entry.seq);
      if (entry.operation == OutboxOperation.delete) {
        await tx.delete(_spec(entry.entity).table, where: 'id = ?', whereArgs: [entry.entityId]);
      }
    });
    _bus.notify(_spec(entry.entity).table);
    _bus.notify(AppDatabase.outbox);
  }

  Future<List<SyncIssue>> getIssues() async {
    final entries = await _outbox.failed(_db);
    final result = <SyncIssue>[];
    for (final e in entries) {
      if (e.entity == OutboxEntity.review) {
        final mistakeId = e.payload?['mistakeId'] as String?;
        final rows = mistakeId == null
            ? const <Map<String, Object?>>[]
            : await _db.query(AppDatabase.mistakes, columns: ['title'], where: 'id = ?', whereArgs: [mistakeId]);
        result.add(SyncIssue(entry: e, title: rows.isEmpty ? '' : rows.first['title'] as String));
        continue;
      }
      final spec = _spec(e.entity);
      var title = (e.payload?[spec.titleField] ?? '').toString();
      if (title.isEmpty && spec.titleField != null) {
        final rows = await _db.query(spec.table, columns: [spec.titleField!], where: 'id = ?', whereArgs: [e.entityId]);
        if (rows.isNotEmpty) title = rows.first[spec.titleField!] as String;
      }
      result.add(SyncIssue(entry: e, title: title));
    }
    return result;
  }

  Future<void> _saveConflict(
    DatabaseExecutor tx,
    String entity,
    String id,
    String localJson,
    Map<String, dynamic> server,
  ) async {
    await tx.delete(AppDatabase.conflicts, where: 'entity = ? AND entityId = ?', whereArgs: [entity, id]);
    await tx.insert(AppDatabase.conflicts, {
      'entity': entity,
      'entityId': id,
      'localData': localJson,
      'serverData': jsonEncode(server),
      'createdAt': DateTime.now().toUtc().millisecondsSinceEpoch,
    });
  }

  Future<void> _removeLocal(DatabaseExecutor tx, String entity, String id) async {
    await tx.delete(_spec(entity).table, where: 'id = ?', whereArgs: [id]);
    await _outbox.discard(tx, entity, [id]);
    await tx.delete(AppDatabase.conflicts, where: 'entity = ? AND entityId = ?', whereArgs: [entity, id]);
  }

  Future<bool> _exists(DatabaseExecutor tx, String table, String id) async =>
      (await tx.query(table, columns: ['id'], where: 'id = ? AND isDeleted = 0', whereArgs: [id], limit: 1))
          .isNotEmpty;

  Future<Map<String, Set<String>>> _conflictIds(DatabaseExecutor tx) async {
    final rows = await tx.query(AppDatabase.conflicts, columns: ['entity', 'entityId']);
    final result = <String, Set<String>>{};
    for (final r in rows) {
      result.putIfAbsent(r['entity'] as String, () => <String>{}).add(r['entityId'] as String);
    }
    return result;
  }

  static const Map<String, String> _labels = {
    'name': 'Name',
    'colorHex': 'Colour',
    'examDate': 'Exam date',
    'subjectId': 'Subject',
    'topicId': 'Topic',
    'title': 'Title',
    'question': 'Question',
    'myAnswer': 'Your answer',
    'correctAnswer': 'Correct answer',
    'mistakeType': 'Type',
    'source': 'Source',
    'severity': 'Severity',
    'fixNote': 'Fix note',
    'status': 'Status',
  };

  Future<List<FieldDiff>> _diffs(String entity, Map<String, dynamic> local, Map<String, dynamic> server) async {
    final diffs = <FieldDiff>[];
    for (final MapEntry(key: field, value: label) in _labels.entries) {
      if (!local.containsKey(field)) continue;
      final mine = await _display(field, local[field]);
      final theirs = await _display(field, server[field]);
      if (mine != theirs) diffs.add(FieldDiff(label, mine, theirs));
    }
    return diffs;
  }

  Future<String> _display(String field, Object? value) async {
    if (value == null || value == '') return '—';
    switch (field) {
      case 'examDate':
        return formatDate(dateFromJson(value)!);
      case 'mistakeType':
        return MistakeType.fromName(value as String).label;
      case 'severity':
        return const {1: 'Minor', 2: 'Medium', 3: 'Serious'}[value] ?? '$value';
      case 'status':
        return value == 'mastered' ? 'Mastered' : 'Active';
      case 'subjectId':
        return await _nameOf(AppDatabase.subjects, value as String) ?? 'Another subject';
      case 'topicId':
        return await _nameOf(AppDatabase.topics, value as String) ?? 'Another topic';
      default:
        return value.toString();
    }
  }

  Future<String?> _nameOf(String table, String id) async {
    final rows = await _db.query(table, columns: ['name'], where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : rows.first['name'] as String;
  }

  DateTime? _parse(String? value) => value == null ? null : DateTime.tryParse(value)?.toUtc();
}
