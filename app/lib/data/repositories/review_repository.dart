import 'dart:math';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants/srs.dart';
import '../../services/change_bus.dart';
import '../local/app_database.dart';
import '../local/outbox_dao.dart';
import '../models/enums.dart';
import '../models/mistake.dart';
import '../models/review_attempt.dart';

class ReviewException implements Exception {
  const ReviewException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Records reviews on this device and moves the mistake to its next Leitner
/// box straight away, so review sessions work offline. The review is queued
/// for the server, which applies the same rules (core/constants/srs.dart).
class ReviewRepository {
  ReviewRepository({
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
  static const _reviews = AppDatabase.reviews;

  Future<ReviewAttempt> record(String mistakeId, ReviewResult result, {DateTime? at}) async {
    final now = (at ?? DateTime.now()).toUtc();
    late ReviewAttempt review;

    await _db.transaction((tx) async {
      final mistake = await _mistake(tx, mistakeId);
      if (mistake == null) throw const ReviewException('This mistake has been deleted.');

      final next = Srs.nextState(mistake.box, mistake.status, result);
      review = ReviewAttempt(
        id: _uuid.v4(),
        mistakeId: mistakeId,
        result: result,
        reviewedAt: now,
        boxBefore: mistake.box,
        boxAfter: next.box,
        statusBefore: mistake.status,
        statusAfter: next.status,
        nextReviewAtBefore: mistake.nextReviewAt,
        lastReviewedAtBefore: mistake.lastReviewedAt,
        createdAt: now,
        updatedAt: now,
        isDirty: true,
      );

      // Same rule as the server: a review recorded late (offline) never moves lastReviewedAt back.
      final lastReviewedAt =
          mistake.lastReviewedAt != null && mistake.lastReviewedAt!.isAfter(now) ? mistake.lastReviewedAt! : now;

      await tx.insert(_reviews, review.toMap());
      // Only the schedule changes; the version stays, as on the server, so a
      // review never causes an edit conflict.
      await tx.update(
        _mistakes,
        {
          'box': next.box,
          'status': next.status.name,
          'nextReviewAt': Srs.nextReviewAt(now, next.box).millisecondsSinceEpoch,
          'lastReviewedAt': lastReviewedAt.millisecondsSinceEpoch,
          'reviewCount': mistake.reviewCount + 1,
        },
        where: 'id = ?',
        whereArgs: [mistakeId],
      );
      await _outbox.addCreate(tx, OutboxEntity.review, review.id, review.toJson());
    });

    _bus.notify(_reviews);
    _bus.notify(_mistakes);
    return review;
  }

  /// Undoes a review and puts the mistake's schedule back. Only the most
  /// recent review of a mistake can be undone (the server has the same rule).
  Future<void> undo(String reviewId) async {
    await _db.transaction((tx) async {
      final rows = await tx.query(_reviews, where: 'id = ? AND isDeleted = 0', whereArgs: [reviewId], limit: 1);
      if (rows.isEmpty) throw const ReviewException('This review has already been undone.');
      final review = ReviewAttempt.fromMap(rows.first);

      final newer = await tx.query(
        _reviews,
        columns: ['id'],
        where: 'mistakeId = ? AND isDeleted = 0 AND id != ? AND reviewedAt > ?',
        whereArgs: [review.mistakeId, review.id, review.reviewedAt.millisecondsSinceEpoch],
        limit: 1,
      );
      if (newer.isNotEmpty) throw const ReviewException('Only the most recent review can be undone.');

      final mistake = await _mistake(tx, review.mistakeId);
      if (mistake != null) {
        await tx.update(
          _mistakes,
          {
            'box': review.boxBefore,
            'status': review.statusBefore.name,
            'nextReviewAt': (review.nextReviewAtBefore ?? mistake.nextReviewAt).millisecondsSinceEpoch,
            'lastReviewedAt': review.lastReviewedAtBefore?.millisecondsSinceEpoch,
            'reviewCount': max(0, mistake.reviewCount - 1),
          },
          where: 'id = ?',
          whereArgs: [mistake.id],
        );
      }

      final neverSent = await _outbox.addDelete(
        tx,
        OutboxEntity.review,
        review.id,
        payload: {'mistakeId': review.mistakeId},
      );
      if (neverSent) {
        await tx.delete(_reviews, where: 'id = ?', whereArgs: [review.id]);
      } else {
        await tx.update(
          _reviews,
          {'isDeleted': 1, 'isDirty': 1, 'updatedAt': DateTime.now().toUtc().millisecondsSinceEpoch},
          where: 'id = ?',
          whereArgs: [review.id],
        );
      }
    });

    _bus.notify(_reviews);
    _bus.notify(_mistakes);
  }

  Future<Mistake?> _mistake(DatabaseExecutor tx, String id) async {
    final rows = await tx.query(_mistakes, where: 'id = ? AND isDeleted = 0', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : Mistake.fromMap(rows.first);
  }
}
