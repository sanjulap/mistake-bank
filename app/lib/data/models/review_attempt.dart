import '../../core/utils/json_utils.dart';
import 'enums.dart';

/// One review of a mistake. The "before" fields keep the previous schedule so a review can be undone.
class ReviewAttempt {
  const ReviewAttempt({
    required this.id,
    required this.mistakeId,
    required this.result,
    required this.reviewedAt,
    required this.boxBefore,
    required this.boxAfter,
    required this.statusBefore,
    required this.statusAfter,
    this.nextReviewAtBefore,
    this.lastReviewedAtBefore,
    this.version = 1,
    this.isDeleted = false,
    required this.createdAt,
    required this.updatedAt,
    this.isDirty = false,
  });

  factory ReviewAttempt.fromJson(Map<String, dynamic> json) => ReviewAttempt(
        id: json['id'] as String,
        mistakeId: json['mistakeId'] as String,
        result: ReviewResult.fromName(json['result'] as String),
        reviewedAt: dateFromJson(json['reviewedAt'])!,
        boxBefore: json['boxBefore'] as int,
        boxAfter: json['boxAfter'] as int,
        statusBefore: MistakeStatus.fromName(json['statusBefore'] as String),
        statusAfter: MistakeStatus.fromName(json['statusAfter'] as String),
        nextReviewAtBefore: dateFromJson(json['nextReviewAtBefore']),
        lastReviewedAtBefore: dateFromJson(json['lastReviewedAtBefore']),
        version: json['version'] as int? ?? 1,
        isDeleted: json['isDeleted'] as bool? ?? false,
        createdAt: dateFromJson(json['createdAt'])!,
        updatedAt: dateFromJson(json['updatedAt'])!,
      );

  factory ReviewAttempt.fromMap(Map<String, Object?> map) => ReviewAttempt(
        id: map['id'] as String,
        mistakeId: map['mistakeId'] as String,
        result: ReviewResult.fromName(map['result'] as String),
        reviewedAt: dateFromMillis(map['reviewedAt'])!,
        boxBefore: map['boxBefore'] as int,
        boxAfter: map['boxAfter'] as int,
        statusBefore: MistakeStatus.fromName(map['statusBefore'] as String),
        statusAfter: MistakeStatus.fromName(map['statusAfter'] as String),
        nextReviewAtBefore: dateFromMillis(map['nextReviewAtBefore']),
        lastReviewedAtBefore: dateFromMillis(map['lastReviewedAtBefore']),
        version: map['version'] as int,
        isDeleted: boolFromDb(map['isDeleted']),
        createdAt: dateFromMillis(map['createdAt'])!,
        updatedAt: dateFromMillis(map['updatedAt'])!,
        isDirty: boolFromDb(map['isDirty']),
      );

  final String id;
  final String mistakeId;
  final ReviewResult result;
  final DateTime reviewedAt;
  final int boxBefore;
  final int boxAfter;
  final MistakeStatus statusBefore;
  final MistakeStatus statusAfter;
  final DateTime? nextReviewAtBefore;
  final DateTime? lastReviewedAtBefore;
  final int version;
  final bool isDeleted;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDirty;

  /// Body of POST /mistakes/:mistakeId/reviews. The server works out the new box itself.
  Map<String, dynamic> toJson() => {
        'id': id,
        'mistakeId': mistakeId,
        'result': result.name,
        'reviewedAt': dateToJson(reviewedAt),
      };

  Map<String, Object?> toMap() => {
        'id': id,
        'mistakeId': mistakeId,
        'result': result.name,
        'reviewedAt': dateToMillis(reviewedAt),
        'boxBefore': boxBefore,
        'boxAfter': boxAfter,
        'statusBefore': statusBefore.name,
        'statusAfter': statusAfter.name,
        'nextReviewAtBefore': dateToMillis(nextReviewAtBefore),
        'lastReviewedAtBefore': dateToMillis(lastReviewedAtBefore),
        'version': version,
        'isDeleted': boolToDb(isDeleted),
        'createdAt': dateToMillis(createdAt),
        'updatedAt': dateToMillis(updatedAt),
        'isDirty': boolToDb(isDirty),
      };

  ReviewAttempt copyWith({int? version, bool? isDeleted, DateTime? updatedAt, bool? isDirty}) => ReviewAttempt(
        id: id,
        mistakeId: mistakeId,
        result: result,
        reviewedAt: reviewedAt,
        boxBefore: boxBefore,
        boxAfter: boxAfter,
        statusBefore: statusBefore,
        statusAfter: statusAfter,
        nextReviewAtBefore: nextReviewAtBefore,
        lastReviewedAtBefore: lastReviewedAtBefore,
        version: version ?? this.version,
        isDeleted: isDeleted ?? this.isDeleted,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        isDirty: isDirty ?? this.isDirty,
      );
}
