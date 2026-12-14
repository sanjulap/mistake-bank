import 'package:flutter/material.dart' show DateUtils;
import 'package:sqflite/sqflite.dart';

import '../../services/change_bus.dart';
import '../local/app_database.dart';
import '../models/dashboard_data.dart';
import '../models/subject.dart';

/// Read-only figures for the dashboard, worked out from the local database
/// so they are available offline.
class StatsRepository {
  StatsRepository({required AppDatabase database, required this._bus}) : _db = database.db;

  final Database _db;
  final ChangeBus _bus;

  static const _subjects = AppDatabase.subjects;
  static const _mistakes = AppDatabase.mistakes;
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
