import 'package:flutter/material.dart' show DateUtils;
import 'package:sqflite/sqflite.dart';

import '../../services/change_bus.dart';
import '../local/app_database.dart';
import '../models/dashboard_data.dart';
import '../models/enums.dart';
import '../models/insights_data.dart';
import '../models/subject.dart';

/// Read-only figures for the dashboard and insights, worked out from the local database
/// so they are available offline.
class StatsRepository {
  StatsRepository({required AppDatabase database, required this._bus}) : _db = database.db;

  final Database _db;
  final ChangeBus _bus;

  static const _subjects = AppDatabase.subjects;
  static const _mistakes = AppDatabase.mistakes;
  static const _topics = AppDatabase.topics;
  static const _reviews = AppDatabase.reviews;

  Stream<String> get changes => _bus.changes;

  Future<DashboardData> getDashboard({DateTime? now}) async {
    final current = now ?? DateTime.now();
    final nowMs = current.toUtc().millisecondsSinceEpoch;

    final subjectRows = await _db.rawQuery('''
      SELECT s.*,
        COUNT(m.id) AS total,
        COALESCE(SUM(m.status = 'mastered'), 0) AS mastered,
        COALESCE(SUM(m.status = 'active' AND m.box > 0), 0) AS learning,
        COALESCE(SUM(m.status = 'active' AND m.nextReviewAt <= ?), 0) AS due
      FROM $_subjects s
      LEFT JOIN $_mistakes m ON m.subjectId = s.id AND m.isDeleted = 0
      WHERE s.isDeleted = 0
      GROUP BY s.id
      ORDER BY s.name COLLATE NOCASE
    ''', [nowMs]);

    final subjects = subjectRows
        .map((r) => SubjectMastery(
              subject: Subject.fromMap(r),
              total: r['total'] as int,
              mastered: r['mastered'] as int,
              learning: r['learning'] as int,
              due: r['due'] as int,
            ))
        .toList();

    final nextDue = Sqflite.firstIntValue(await _db.rawQuery(
      "SELECT MIN(nextReviewAt) FROM $_mistakes WHERE isDeleted = 0 AND status = 'active' AND nextReviewAt > ?",
      [nowMs],
    ));

    final reviewDays = await _reviewDays(current);
    final today = DateUtils.dateOnly(current.toLocal());
    final reviewedToday = Sqflite.firstIntValue(await _db.rawQuery(
          'SELECT COUNT(*) FROM $_reviews WHERE isDeleted = 0 AND reviewedAt >= ?',
          [today.toUtc().millisecondsSinceEpoch],
        )) ??
        0;

    return DashboardData(
      dueCount: subjects.fold(0, (sum, s) => sum + s.due),
      nextDueAt: nextDue == null ? null : DateTime.fromMillisecondsSinceEpoch(nextDue, isUtc: true),
      reviewedToday: reviewedToday,
      streakDays: streakFrom(reviewDays, today),
      totalMistakes: subjects.fold(0, (sum, s) => sum + s.total),
      masteredCount: subjects.fold(0, (sum, s) => sum + s.mastered),
      subjects: subjects,
    );
  }

  /// Mistake types, weakest topics and weekly reviews, for all subjects or one.
  Future<InsightsData> getInsights({String? subjectId, DateTime? now, int weeks = 8, int topicLimit = 5}) async {
    final current = (now ?? DateTime.now()).toLocal();
    final subjectFilter = subjectId == null ? '' : 'AND m.subjectId = ?';
    final subjectArgs = [?subjectId];

    final typeRows = await _db.rawQuery('''
      SELECT m.mistakeType AS type, COUNT(*) AS n
      FROM $_mistakes m
      WHERE m.isDeleted = 0 $subjectFilter
      GROUP BY m.mistakeType
      ORDER BY n DESC
    ''', subjectArgs);

    final missesSince = current.toUtc().subtract(const Duration(days: InsightsData.missWindowDays)).millisecondsSinceEpoch;
    final topicRows = await _db.rawQuery('''
      SELECT m.subjectId, s.name AS subjectName, s.colorHex AS subjectColorHex,
        t.id AS topicId, t.name AS topicName,
        COUNT(*) AS total,
        SUM(m.status = 'active') AS active,
        (SELECT COUNT(*) FROM $_reviews r
          JOIN $_mistakes m2 ON m2.id = r.mistakeId
          WHERE r.isDeleted = 0 AND r.result = 'missed' AND r.reviewedAt >= ?
            AND m2.isDeleted = 0 AND m2.subjectId = m.subjectId
            AND COALESCE(m2.topicId, '') = COALESCE(t.id, '')) AS recentMisses
      FROM $_mistakes m
      JOIN $_subjects s ON s.id = m.subjectId AND s.isDeleted = 0
      LEFT JOIN $_topics t ON t.id = m.topicId AND t.isDeleted = 0
      WHERE m.isDeleted = 0 $subjectFilter
      GROUP BY m.subjectId, t.id
      HAVING active > 0
      ORDER BY active DESC, recentMisses DESC, total DESC
      LIMIT ?
    ''', [missesSince, ...subjectArgs, topicLimit]);

    final thisWeek = weekStart(current);
    final firstWeek = DateUtils.addDaysToDate(thisWeek, -7 * (weeks - 1));
    final reviewRows = await _db.rawQuery('''
      SELECT r.result, r.reviewedAt
      FROM $_reviews r
      JOIN $_mistakes m ON m.id = r.mistakeId
      WHERE r.isDeleted = 0 AND m.isDeleted = 0 AND r.reviewedAt >= ? $subjectFilter
    ''', [firstWeek.toUtc().millisecondsSinceEpoch, ...subjectArgs]);

    final counts = List.generate(weeks, (_) => <ReviewResult, int>{});
    for (final r in reviewRows) {
      final at = DateTime.fromMillisecondsSinceEpoch(r['reviewedAt'] as int, isUtc: true).toLocal();
      final index = weekStart(at).difference(firstWeek).inDays ~/ 7;
      if (index < 0 || index >= weeks) continue;
      final result = ReviewResult.fromName(r['result'] as String);
      counts[index][result] = (counts[index][result] ?? 0) + 1;
    }

    return InsightsData(
      types: [for (final r in typeRows) TypeShare(MistakeType.fromName(r['type'] as String), r['n'] as int)],
      weakTopics: [
        for (final r in topicRows)
          TopicWeakness(
            subjectId: r['subjectId'] as String,
            subjectName: r['subjectName'] as String,
            subjectColorHex: r['subjectColorHex'] as String,
            topicId: r['topicId'] as String?,
            topicName: r['topicName'] as String?,
            active: r['active'] as int,
            total: r['total'] as int,
            recentMisses: r['recentMisses'] as int,
          ),
      ],
      weeks: [
        for (var i = 0; i < weeks; i++)
          WeekReviews(
            DateUtils.addDaysToDate(firstWeek, 7 * i),
            got: counts[i][ReviewResult.got] ?? 0,
            partly: counts[i][ReviewResult.partly] ?? 0,
            missed: counts[i][ReviewResult.missed] ?? 0,
          ),
      ],
    );
  }

  /// Monday 00:00 (local) of the week containing [day].
  static DateTime weekStart(DateTime day) {
    final date = DateUtils.dateOnly(day.toLocal());
    return DateUtils.addDaysToDate(date, 1 - date.weekday);
  }

  /// Local calendar days (midnight) that have at least one review.
  Future<Set<DateTime>> _reviewDays(DateTime now) async {
    final since = now.toUtc().subtract(const Duration(days: 400)).millisecondsSinceEpoch;
    final rows = await _db.rawQuery(
      'SELECT reviewedAt FROM $_reviews WHERE isDeleted = 0 AND reviewedAt >= ?',
      [since],
    );
    return {
      for (final r in rows)
        DateUtils.dateOnly(DateTime.fromMillisecondsSinceEpoch(r['reviewedAt'] as int, isUtc: true).toLocal()),
    };
  }

  /// Counts back from [today] (or yesterday, so a streak is not lost before
  /// the day's reviews are done) while each day has a review.
  static int streakFrom(Set<DateTime> days, DateTime today) {
    var day = DateUtils.dateOnly(today);
    if (!days.contains(day)) day = DateUtils.addDaysToDate(day, -1);
    var streak = 0;
    while (days.contains(day)) {
      streak++;
      day = DateUtils.addDaysToDate(day, -1);
    }
    return streak;
  }
}
