import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants/srs.dart';
import '../../services/change_bus.dart';
import '../local/app_database.dart';
import '../local/outbox_dao.dart';
import '../models/enums.dart';
import '../models/mistake.dart';
import '../models/mistake_query.dart';
import '../models/mistake_views.dart';
import '../models/review_attempt.dart';
import '../models/subject.dart';
import '../models/topic.dart';

class MistakeRepository {
  MistakeRepository({
    required AppDatabase database,
    required this._bus,
    this._outbox = const OutboxDao(),
    this._uuid = const Uuid(),
  }) : _db = database.db;

  final Database _db;
  final ChangeBus _bus;
  final OutboxDao _outbox;
  final Uuid _uuid;

  static const _mistakes = AppDatabase.mistakes;
  static const _subjects = AppDatabase.subjects;
  static const _topics = AppDatabase.topics;
  static const _reviews = AppDatabase.reviews;

  Stream<String> get changes => _bus.changes;

  Future<List<MistakeListItem>> query(MistakeQuery query, {DateTime? now}) async {
    final where = <String>['m.isDeleted = 0'];
    final args = <Object?>[];

    if (query.subjectId != null) {
      where.add('m.subjectId = ?');
      args.add(query.subjectId);
    }
    if (query.topicId != null) {
      where.add('m.topicId = ?');
      args.add(query.topicId);
    }
    if (query.type != null) {
      where.add('m.mistakeType = ?');
      args.add(query.type!.name);
    }
    switch (query.status) {
      case MistakeFilterStatus.all:
        break;
      case MistakeFilterStatus.active:
        where.add("m.status = 'active'");
      case MistakeFilterStatus.mastered:
        where.add("m.status = 'mastered'");
      case MistakeFilterStatus.due:
        where.add("m.status = 'active' AND m.nextReviewAt <= ?");
        args.add((now ?? DateTime.now()).toUtc().millisecondsSinceEpoch);
    }
    final search = query.search.trim();
    if (search.isNotEmpty) {
      // Escape LIKE wildcards so a search for "50%" matches the text literally.
      final pattern = '%${search.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_')}%';
      where.add(r"(m.title LIKE ? ESCAPE '\' OR m.question LIKE ? ESCAPE '\' "
          r"OR m.source LIKE ? ESCAPE '\' OR m.fixNote LIKE ? ESCAPE '\')");
      args.addAll([pattern, pattern, pattern, pattern]);
    }

    final orderBy = switch (query.sort) {
      MistakeSort.newest => 'm.createdAt DESC',
      MistakeSort.oldest => 'm.createdAt ASC',
      MistakeSort.nextReview => "CASE m.status WHEN 'active' THEN 0 ELSE 1 END, m.nextReviewAt ASC",
      MistakeSort.severity => 'm.severity DESC, m.createdAt DESC',
    };

    final rows = await _db.rawQuery('''
      SELECT m.*, s.name AS subjectName, s.colorHex AS subjectColorHex, t.name AS topicName
      FROM $_mistakes m
      JOIN $_subjects s ON s.id = m.subjectId
      LEFT JOIN $_topics t ON t.id = m.topicId AND t.isDeleted = 0
      WHERE ${where.join(' AND ')}
      ORDER BY $orderBy
    ''', args);

    return rows
        .map((r) => MistakeListItem(
              mistake: Mistake.fromMap(r),
              subjectName: r['subjectName'] as String,
              subjectColorHex: r['subjectColorHex'] as String,
              topicName: r['topicName'] as String?,
            ))
        .toList();
  }

  Future<MistakeDetail?> getDetail(String id) async {
    final rows = await _db.query(_mistakes, where: 'id = ? AND isDeleted = 0', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return null;
    final mistake = Mistake.fromMap(rows.first);

    final subjectRows = await _db.query(_subjects, where: 'id = ?', whereArgs: [mistake.subjectId], limit: 1);
    if (subjectRows.isEmpty) return null;

    final topicRows = mistake.topicId == null
        ? const <Map<String, Object?>>[]
        : await _db.query(_topics, where: 'id = ? AND isDeleted = 0', whereArgs: [mistake.topicId], limit: 1);

    final reviewRows = await _db.query(
      _reviews,
      where: 'mistakeId = ? AND isDeleted = 0',
      whereArgs: [id],
      orderBy: 'reviewedAt DESC',
    );

    return MistakeDetail(
      mistake: mistake,
      subject: Subject.fromMap(subjectRows.first),
      topic: topicRows.isEmpty ? null : Topic.fromMap(topicRows.first),
      reviews: reviewRows.map(ReviewAttempt.fromMap).toList(),
    );
  }

  Future<Mistake> create(MistakeInput input) async {
    final now = DateTime.now().toUtc();
    final mistake = Mistake(
      id: _uuid.v4(),
      subjectId: input.subjectId,
      topicId: input.topicId,
      title: input.title.trim(),
      question: input.question.trim(),
      myAnswer: input.myAnswer.trim(),
      correctAnswer: input.correctAnswer.trim(),
      mistakeType: input.mistakeType,
      source: input.source.trim(),
      severity: input.severity,
      fixNote: input.fixNote.trim(),
      // Same first review time as the server, so the mistake appears due tomorrow even offline.
      nextReviewAt: Srs.nextReviewAt(now, 0),
      createdAt: now,
      updatedAt: now,
      isDirty: true,
    );

    await _db.transaction((tx) async {
      await tx.insert(_mistakes, mistake.toMap());
      await _outbox.addCreate(tx, OutboxEntity.mistake, mistake.id, mistake.toJson());
    });
    _bus.notify(_mistakes);
    return mistake;
  }

  Future<Mistake> update(Mistake original, MistakeInput input) => _save(
        original,
        original.copyWith(
          subjectId: input.subjectId,
          topicId: input.topicId,
          clearTopic: input.topicId == null,
          title: input.title.trim(),
          question: input.question.trim(),
          myAnswer: input.myAnswer.trim(),
          correctAnswer: input.correctAnswer.trim(),
          mistakeType: input.mistakeType,
          source: input.source.trim(),
          severity: input.severity,
          fixNote: input.fixNote.trim(),
        ),
      );

  /// Marks a mistake as mastered, or brings it back for review straight away.
  Future<Mistake> setMastered(Mistake original, bool mastered) {
    final status = mastered ? MistakeStatus.mastered : MistakeStatus.active;
    return _save(
      original,
      original.copyWith(
        status: status,
        nextReviewAt: mastered ? null : DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> delete(String id) async {
    await _db.transaction((tx) async {
      final reviewIds = (await tx.query(_reviews, columns: ['id'], where: 'mistakeId = ?', whereArgs: [id]))
          .map((r) => r['id'] as String)
          .toList();
      await _outbox.discard(tx, OutboxEntity.review, reviewIds);
      await tx.delete(_reviews, where: 'mistakeId = ?', whereArgs: [id]);

      final neverSent = await _outbox.addDelete(tx, OutboxEntity.mistake, id);
      if (neverSent) {
        await tx.delete(_mistakes, where: 'id = ?', whereArgs: [id]);
      } else {
        await tx.update(
          _mistakes,
          {'isDeleted': 1, 'isDirty': 1, 'updatedAt': DateTime.now().toUtc().millisecondsSinceEpoch},
          where: 'id = ?',
          whereArgs: [id],
        );
      }
    });
    _bus.notify(_mistakes);
  }

  Future<Mistake> _save(Mistake original, Mistake changed) async {
    final updated = changed.copyWith(updatedAt: DateTime.now().toUtc(), isDirty: true);
    await _db.transaction((tx) async {
      await tx.update(_mistakes, updated.toMap(), where: 'id = ?', whereArgs: [original.id]);
      await _outbox.addUpdate(tx, OutboxEntity.mistake, original.id, updated.toJson(), original.version);
    });
    _bus.notify(_mistakes);
    return updated;
  }
}
