import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'app_database.dart';

class OutboxEntity {
  OutboxEntity._();

  static const String subject = 'subject';
  static const String topic = 'topic';
  static const String mistake = 'mistake';
  static const String review = 'review';
}

class OutboxOperation {
  OutboxOperation._();

  static const String create = 'create';
  static const String update = 'update';
  static const String delete = 'delete';
}

class OutboxEntry {
  const OutboxEntry({
    required this.seq,
    required this.entity,
    required this.entityId,
    required this.operation,
    this.payload,
    this.payloadJson,
    this.baseVersion,
    required this.createdAt,
    this.attempts = 0,
    this.lastError,
  });

  factory OutboxEntry.fromMap(Map<String, Object?> map) => OutboxEntry(
        seq: map['seq'] as int,
        entity: map['entity'] as String,
        entityId: map['entityId'] as String,
        operation: map['operation'] as String,
        payload: map['payload'] == null ? null : jsonDecode(map['payload'] as String) as Map<String, dynamic>,
        payloadJson: map['payload'] as String?,
        baseVersion: map['baseVersion'] as int?,
        createdAt: DateTime.fromMillisecondsSinceEpoch(map['createdAt'] as int, isUtc: true),
        attempts: map['attempts'] as int,
        lastError: map['lastError'] as String?,
      );

  final int seq;
  final String entity;
  final String entityId;
  final String operation;
  final Map<String, dynamic>? payload;

  /// The payload exactly as stored, used to tell whether it changed while a request was in flight.
  final String? payloadJson;
  final int? baseVersion;
  final DateTime createdAt;
  final int attempts;
  final String? lastError;

  bool get isFailed => lastError != null;
}

/// Queue of local writes waiting to be sent to the API.
///
/// Writes to the same record are merged so the queue holds at most one create
/// or update per record: an edit to an unsent create changes the create's
/// payload, and repeated edits keep the version the first edit was based on.
class OutboxDao {
  const OutboxDao();

  static const String _table = AppDatabase.outbox;

  Future<void> addCreate(DatabaseExecutor db, String entity, String id, Map<String, dynamic> payload) =>
      _insert(db, entity, id, OutboxOperation.create, payload: payload);

  Future<void> addUpdate(
    DatabaseExecutor db,
    String entity,
    String id,
    Map<String, dynamic> payload,
    int baseVersion,
  ) async {
    final pending = await pendingFor(db, entity, id);
    final existing = pending.where(
      (e) => e.operation == OutboxOperation.create || e.operation == OutboxOperation.update,
    );
    if (existing.isNotEmpty) {
      // A new edit may fix whatever made the last attempt fail, so it is tried again.
      await db.update(
        _table,
        {'payload': jsonEncode(payload), 'lastError': null, 'attempts': 0},
        where: 'seq = ?',
        whereArgs: [existing.first.seq],
      );
      return;
    }
    await _insert(db, entity, id, OutboxOperation.update, payload: payload, baseVersion: baseVersion);
  }

  /// Queues a delete. Returns true when the record was never sent to the
  /// server, in which case nothing is queued and the caller can remove it locally.
  /// Deletes carry no base version: a delete wins over an edit made elsewhere.
  /// A [payload] carries extra details the request needs (a review's mistakeId).
  Future<bool> addDelete(DatabaseExecutor db, String entity, String id, {Map<String, dynamic>? payload}) async {
    final pending = await pendingFor(db, entity, id);
    final neverSent = pending.any((e) => e.operation == OutboxOperation.create);
    await discard(db, entity, [id]);
    if (!neverSent) await _insert(db, entity, id, OutboxOperation.delete, payload: payload);
    return neverSent;
  }

  Future<void> discard(DatabaseExecutor db, String entity, List<String> ids) async {
    if (ids.isEmpty) return;
    final marks = List.filled(ids.length, '?').join(',');
    await db.delete(_table, where: 'entity = ? AND entityId IN ($marks)', whereArgs: [entity, ...ids]);
  }

  /// Removes a deleted topic from queued mistake payloads, matching the server,
  /// which clears topicId on mistakes when their topic is deleted.
  Future<void> clearTopicFromMistakes(DatabaseExecutor db, String topicId) async {
    final rows = await db.query(_table, where: 'entity = ? AND payload IS NOT NULL', whereArgs: [OutboxEntity.mistake]);
    for (final row in rows) {
      final payload = jsonDecode(row['payload'] as String) as Map<String, dynamic>;
      if (payload['topicId'] != topicId) continue;
      payload['topicId'] = null;
      await db.update(_table, {'payload': jsonEncode(payload)}, where: 'seq = ?', whereArgs: [row['seq']]);
    }
  }

  Future<List<OutboxEntry>> pendingFor(DatabaseExecutor db, String entity, String id) async {
    final rows = await db.query(
      _table,
      where: 'entity = ? AND entityId = ?',
      whereArgs: [entity, id],
      orderBy: 'seq',
    );
    return rows.map(OutboxEntry.fromMap).toList();
  }

  Future<List<OutboxEntry>> all(DatabaseExecutor db) async {
    final rows = await db.query(_table, orderBy: 'seq');
    return rows.map(OutboxEntry.fromMap).toList();
  }

  Future<int> count(DatabaseExecutor db) async =>
      Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM $_table')) ?? 0;

  Future<int> failedCount(DatabaseExecutor db) async =>
      Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM $_table WHERE lastError IS NOT NULL')) ?? 0;

  Future<int> sendableCount(DatabaseExecutor db) async =>
      Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM $_table WHERE lastError IS NULL')) ?? 0;

  /// The oldest entry that has not failed, i.e. the next one to send.
  Future<OutboxEntry?> nextSendable(DatabaseExecutor db) async {
    final rows = await db.query(_table, where: 'lastError IS NULL', orderBy: 'seq', limit: 1);
    return rows.isEmpty ? null : OutboxEntry.fromMap(rows.first);
  }

  Future<OutboxEntry?> bySeq(DatabaseExecutor db, int seq) async {
    final rows = await db.query(_table, where: 'seq = ?', whereArgs: [seq], limit: 1);
    return rows.isEmpty ? null : OutboxEntry.fromMap(rows.first);
  }

  Future<List<OutboxEntry>> failed(DatabaseExecutor db) async {
    final rows = await db.query(_table, where: 'lastError IS NOT NULL', orderBy: 'seq');
    return rows.map(OutboxEntry.fromMap).toList();
  }

  /// Ids of every record with a queued write, keyed by entity.
  Future<Map<String, Set<String>>> pendingIds(DatabaseExecutor db) async {
    final rows = await db.query(_table, columns: ['entity', 'entityId']);
    final result = <String, Set<String>>{};
    for (final r in rows) {
      result.putIfAbsent(r['entity'] as String, () => <String>{}).add(r['entityId'] as String);
    }
    return result;
  }

  /// Ids of mistakes that have a review or an undo waiting to be sent.
  Future<Set<String>> mistakesWithPendingReviews(DatabaseExecutor db) async {
    final rows = await db.query(_table, columns: ['payload'], where: 'entity = ?', whereArgs: [OutboxEntity.review]);
    return {
      for (final r in rows)
        if (r['payload'] != null) (jsonDecode(r['payload'] as String) as Map<String, dynamic>)['mistakeId'] as String,
    };
  }

  Future<void> remove(DatabaseExecutor db, int seq) => db.delete(_table, where: 'seq = ?', whereArgs: [seq]);

  /// Turns an entry into an update of [version]. Used when the record was
  /// edited while its previous write was in flight.
  Future<void> rebase(DatabaseExecutor db, int seq, int version) => db.update(
        _table,
        {'operation': OutboxOperation.update, 'baseVersion': version},
        where: 'seq = ?',
        whereArgs: [seq],
      );

  Future<void> markFailed(DatabaseExecutor db, int seq, String message) =>
      db.rawUpdate('UPDATE $_table SET lastError = ?, attempts = attempts + 1 WHERE seq = ?', [message, seq]);

  Future<void> clearFailures(DatabaseExecutor db) =>
      db.update(_table, {'lastError': null}, where: 'lastError IS NOT NULL');

  Future<void> _insert(
    DatabaseExecutor db,
    String entity,
    String id,
    String operation, {
    Map<String, dynamic>? payload,
    int? baseVersion,
  }) =>
      db.insert(_table, {
        'entity': entity,
        'entityId': id,
        'operation': operation,
        'payload': payload == null ? null : jsonEncode(payload),
        'baseVersion': baseVersion,
        'createdAt': DateTime.now().toUtc().millisecondsSinceEpoch,
      });
}
