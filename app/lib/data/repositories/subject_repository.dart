import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../core/errors/app_exception.dart';
import '../../services/change_bus.dart';
import '../local/app_database.dart';
import '../local/outbox_dao.dart';
import '../models/subject.dart';
import '../models/subject_summary.dart';
import '../models/topic.dart';

/// Subjects and their topics. Every write goes to SQLite and the outbox in one
/// transaction; the sync service sends the outbox to the API later.
class SubjectRepository {
  SubjectRepository({
    required AppDatabase database,
    required this._bus,
    this._outbox = const OutboxDao(),
    this._uuid = const Uuid(),
  }) : _db = database.db;

  final Database _db;
  final ChangeBus _bus;
  final OutboxDao _outbox;
  final Uuid _uuid;

  static const _subjects = AppDatabase.subjects;
  static const _topics = AppDatabase.topics;
  static const _mistakes = AppDatabase.mistakes;
  static const _reviews = AppDatabase.reviews;

  Stream<String> get changes => _bus.changes;

  Future<List<Subject>> getSubjects() async {
    final rows = await _db.query(_subjects, where: 'isDeleted = 0', orderBy: 'name COLLATE NOCASE');
    return rows.map(Subject.fromMap).toList();
  }

  Future<List<SubjectSummary>> getSummaries({DateTime? now}) async {
    final nowMs = (now ?? DateTime.now()).toUtc().millisecondsSinceEpoch;
    final rows = await _db.rawQuery('''
      SELECT s.*,
        (SELECT COUNT(*) FROM $_topics t WHERE t.subjectId = s.id AND t.isDeleted = 0) AS topicCount,
        (SELECT COUNT(*) FROM $_mistakes m WHERE m.subjectId = s.id AND m.isDeleted = 0) AS mistakeCount,
        (SELECT COUNT(*) FROM $_mistakes m WHERE m.subjectId = s.id AND m.isDeleted = 0
            AND m.status = 'active' AND m.nextReviewAt <= ?) AS dueCount,
        (SELECT COUNT(*) FROM $_mistakes m WHERE m.subjectId = s.id AND m.isDeleted = 0
            AND m.status = 'mastered') AS masteredCount
      FROM $_subjects s
      WHERE s.isDeleted = 0
      ORDER BY s.name COLLATE NOCASE
    ''', [nowMs]);

    return rows
        .map((r) => SubjectSummary(
              subject: Subject.fromMap(r),
              topicCount: r['topicCount'] as int,
              mistakeCount: r['mistakeCount'] as int,
              dueCount: r['dueCount'] as int,
              masteredCount: r['masteredCount'] as int,
            ))
        .toList();
  }

  Future<Subject?> getSubject(String id) async {
    final rows = await _db.query(_subjects, where: 'id = ? AND isDeleted = 0', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : Subject.fromMap(rows.first);
  }

  Future<Subject> createSubject({required String name, required String colorHex, DateTime? examDate}) async {
    final now = DateTime.now().toUtc();
    final subject = Subject(
      id: _uuid.v4(),
      name: name.trim(),
      colorHex: colorHex,
      examDate: examDate?.toUtc(),
      createdAt: now,
      updatedAt: now,
      isDirty: true,
    );

    await _db.transaction((tx) async {
      await _ensureUniqueSubjectName(tx, subject.name);
      await tx.insert(_subjects, subject.toMap());
      await _outbox.addCreate(tx, OutboxEntity.subject, subject.id, subject.toJson());
    });
    _bus.notify(_subjects);
    return subject;
  }

  Future<Subject> updateSubject(Subject original, {required String name, required String colorHex, DateTime? examDate}) async {
    final updated = original.copyWith(
      name: name.trim(),
      colorHex: colorHex,
      examDate: examDate?.toUtc(),
      clearExamDate: examDate == null,
      updatedAt: DateTime.now().toUtc(),
      isDirty: true,
    );

    await _db.transaction((tx) async {
      await _ensureUniqueSubjectName(tx, updated.name, exceptId: original.id);
      await tx.update(_subjects, updated.toMap(), where: 'id = ?', whereArgs: [original.id]);
      await _outbox.addUpdate(tx, OutboxEntity.subject, original.id, updated.toJson(), original.version);
    });
    _bus.notify(_subjects);
    return updated;
  }

  /// Deletes the subject with its topics, mistakes and reviews, as the server does.
  Future<void> deleteSubject(String id) async {
    await _db.transaction((tx) async {
      final topicIds = await _ids(tx, _topics, 'subjectId = ?', [id]);
      final mistakeIds = await _ids(tx, _mistakes, 'subjectId = ?', [id]);
      final reviewIds = mistakeIds.isEmpty
          ? <String>[]
          : await _ids(tx, _reviews, 'mistakeId IN (${_marks(mistakeIds)})', mistakeIds);

      // The server cascades these itself, so their own queued writes are dropped.
      await _outbox.discard(tx, OutboxEntity.topic, topicIds);
      await _outbox.discard(tx, OutboxEntity.mistake, mistakeIds);
      await _outbox.discard(tx, OutboxEntity.review, reviewIds);
      await tx.delete(_topics, where: 'subjectId = ?', whereArgs: [id]);
      await tx.delete(_mistakes, where: 'subjectId = ?', whereArgs: [id]);
      if (mistakeIds.isNotEmpty) {
        await tx.delete(_reviews, where: 'mistakeId IN (${_marks(mistakeIds)})', whereArgs: mistakeIds);
      }

      await _markDeleted(tx, _subjects, OutboxEntity.subject, id);
    });
    _bus.notify(_subjects);
  }

  Future<List<TopicSummary>> getTopics(String subjectId) async {
    final rows = await _db.rawQuery('''
      SELECT t.*,
        (SELECT COUNT(*) FROM $_mistakes m WHERE m.topicId = t.id AND m.isDeleted = 0) AS mistakeCount
      FROM $_topics t
      WHERE t.subjectId = ? AND t.isDeleted = 0
      ORDER BY t.name COLLATE NOCASE
    ''', [subjectId]);
    return rows.map((r) => TopicSummary(topic: Topic.fromMap(r), mistakeCount: r['mistakeCount'] as int)).toList();
  }

  Future<Topic> createTopic(String subjectId, String name) async {
    final now = DateTime.now().toUtc();
    final topic = Topic(
      id: _uuid.v4(),
      subjectId: subjectId,
      name: name.trim(),
      createdAt: now,
      updatedAt: now,
      isDirty: true,
    );

    await _db.transaction((tx) async {
      await _ensureUniqueTopicName(tx, subjectId, topic.name);
      await tx.insert(_topics, topic.toMap());
      await _outbox.addCreate(tx, OutboxEntity.topic, topic.id, topic.toJson());
    });
    _bus.notify(_topics);
    return topic;
  }

  Future<Topic> renameTopic(Topic original, String name) async {
    final updated = original.copyWith(name: name.trim(), updatedAt: DateTime.now().toUtc(), isDirty: true);

    await _db.transaction((tx) async {
      await _ensureUniqueTopicName(tx, original.subjectId, updated.name, exceptId: original.id);
      await tx.update(_topics, updated.toMap(), where: 'id = ?', whereArgs: [original.id]);
      await _outbox.addUpdate(tx, OutboxEntity.topic, original.id, updated.toJson(), original.version);
    });
    _bus.notify(_topics);
    return updated;
  }

  /// Deletes the topic. Its mistakes stay in the subject without a topic.
  Future<void> deleteTopic(String id) async {
    await _db.transaction((tx) async {
      await tx.update(_mistakes, {'topicId': null}, where: 'topicId = ?', whereArgs: [id]);
      await _outbox.clearTopicFromMistakes(tx, id);
      await _markDeleted(tx, _topics, OutboxEntity.topic, id);
    });
    _bus.notify(_topics);
  }

  /// Soft-deletes a record the server knows about, or removes one it has never seen.
  Future<void> _markDeleted(Transaction tx, String table, String entity, String id) async {
    final neverSent = await _outbox.addDelete(tx, entity, id);
    if (neverSent) {
      await tx.delete(table, where: 'id = ?', whereArgs: [id]);
    } else {
      await tx.update(
        table,
        {'isDeleted': 1, 'isDirty': 1, 'updatedAt': DateTime.now().toUtc().millisecondsSinceEpoch},
        where: 'id = ?',
        whereArgs: [id],
      );
    }
  }

  Future<void> _ensureUniqueSubjectName(DatabaseExecutor db, String name, {String? exceptId}) async {
    final rows = await db.query(
      _subjects,
      columns: ['id'],
      where: 'isDeleted = 0 AND name = ? COLLATE NOCASE AND id != ?',
      whereArgs: [name, exceptId ?? ''],
      limit: 1,
    );
    if (rows.isNotEmpty) throw _duplicate('name', 'You already have a subject called "$name"');
  }

  Future<void> _ensureUniqueTopicName(DatabaseExecutor db, String subjectId, String name, {String? exceptId}) async {
    final rows = await db.query(
      _topics,
      columns: ['id'],
      where: 'isDeleted = 0 AND subjectId = ? AND name = ? COLLATE NOCASE AND id != ?',
      whereArgs: [subjectId, name, exceptId ?? ''],
      limit: 1,
    );
    if (rows.isNotEmpty) throw _duplicate('name', 'This subject already has a topic called "$name"');
  }

  AppException _duplicate(String field, String message) => AppException(
        code: 'DUPLICATE',
        message: message,
        details: [
          {'field': field, 'message': message},
        ],
      );

  Future<List<String>> _ids(DatabaseExecutor db, String table, String where, List<Object?> args) async {
    final rows = await db.query(table, columns: ['id'], where: where, whereArgs: args);
    return rows.map((r) => r['id'] as String).toList();
  }

  String _marks(List<Object?> values) => List.filled(values.length, '?').join(',');
}
