import '../../core/utils/json_utils.dart';
import 'enums.dart';

class Mistake {
  const Mistake({
    required this.id,
    required this.subjectId,
    this.topicId,
    required this.title,
    required this.question,
    this.myAnswer = '',
    required this.correctAnswer,
    required this.mistakeType,
    this.source = '',
    this.severity = 2,
    this.fixNote = '',
    this.status = MistakeStatus.active,
    this.box = 0,
    required this.nextReviewAt,
    this.lastReviewedAt,
    this.reviewCount = 0,
    this.version = 1,
    this.isDeleted = false,
    required this.createdAt,
    required this.updatedAt,
    this.isDirty = false,
  });

  factory Mistake.fromJson(Map<String, dynamic> json) => Mistake(
        id: json['id'] as String,
        subjectId: json['subjectId'] as String,
        topicId: json['topicId'] as String?,
        title: json['title'] as String,
        question: json['question'] as String,
        myAnswer: json['myAnswer'] as String? ?? '',
        correctAnswer: json['correctAnswer'] as String,
        mistakeType: MistakeType.fromName(json['mistakeType'] as String),
        source: json['source'] as String? ?? '',
        severity: json['severity'] as int? ?? 2,
        fixNote: json['fixNote'] as String? ?? '',
        status: MistakeStatus.fromName(json['status'] as String? ?? 'active'),
        box: json['box'] as int? ?? 0,
        nextReviewAt: dateFromJson(json['nextReviewAt'])!,
        lastReviewedAt: dateFromJson(json['lastReviewedAt']),
        reviewCount: json['reviewCount'] as int? ?? 0,
        version: json['version'] as int? ?? 1,
        isDeleted: json['isDeleted'] as bool? ?? false,
        createdAt: dateFromJson(json['createdAt'])!,
        updatedAt: dateFromJson(json['updatedAt'])!,
      );

  factory Mistake.fromMap(Map<String, Object?> map) => Mistake(
        id: map['id'] as String,
        subjectId: map['subjectId'] as String,
        topicId: map['topicId'] as String?,
        title: map['title'] as String,
        question: map['question'] as String,
        myAnswer: map['myAnswer'] as String,
        correctAnswer: map['correctAnswer'] as String,
        mistakeType: MistakeType.fromName(map['mistakeType'] as String),
        source: map['source'] as String,
        severity: map['severity'] as int,
        fixNote: map['fixNote'] as String,
        status: MistakeStatus.fromName(map['status'] as String),
        box: map['box'] as int,
        nextReviewAt: dateFromMillis(map['nextReviewAt'])!,
        lastReviewedAt: dateFromMillis(map['lastReviewedAt']),
        reviewCount: map['reviewCount'] as int,
        version: map['version'] as int,
        isDeleted: boolFromDb(map['isDeleted']),
        createdAt: dateFromMillis(map['createdAt'])!,
        updatedAt: dateFromMillis(map['updatedAt'])!,
        isDirty: boolFromDb(map['isDirty']),
      );

  final String id;
  final String subjectId;
  final String? topicId;
  final String title;
  final String question;
  final String myAnswer;
  final String correctAnswer;
  final MistakeType mistakeType;
  final String source;
  final int severity;
  final String fixNote;
  final MistakeStatus status;

  // Review schedule: changed only by reviews, never sent in create/update payloads.
  final int box;
  final DateTime nextReviewAt;
  final DateTime? lastReviewedAt;
  final int reviewCount;

  final int version;
  final bool isDeleted;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDirty;

  bool get isMastered => status == MistakeStatus.mastered;

  bool isDueAt(DateTime now) => !isDeleted && !isMastered && !nextReviewAt.isAfter(now);

  Map<String, dynamic> toJson() => {
        'id': id,
        'subjectId': subjectId,
        'topicId': topicId,
        'title': title,
        'question': question,
        'myAnswer': myAnswer,
        'correctAnswer': correctAnswer,
        'mistakeType': mistakeType.name,
        'source': source,
        'severity': severity,
        'fixNote': fixNote,
        'status': status.name,
      };

  Map<String, Object?> toMap() => {
        'id': id,
        'subjectId': subjectId,
        'topicId': topicId,
        'title': title,
        'question': question,
        'myAnswer': myAnswer,
        'correctAnswer': correctAnswer,
        'mistakeType': mistakeType.name,
        'source': source,
        'severity': severity,
        'fixNote': fixNote,
        'status': status.name,
        'box': box,
        'nextReviewAt': dateToMillis(nextReviewAt),
        'lastReviewedAt': dateToMillis(lastReviewedAt),
        'reviewCount': reviewCount,
        'version': version,
        'isDeleted': boolToDb(isDeleted),
        'createdAt': dateToMillis(createdAt),
        'updatedAt': dateToMillis(updatedAt),
        'isDirty': boolToDb(isDirty),
      };

  Mistake copyWith({
    String? subjectId,
    String? topicId,
    bool clearTopic = false,
    String? title,
    String? question,
    String? myAnswer,
    String? correctAnswer,
    MistakeType? mistakeType,
    String? source,
    int? severity,
    String? fixNote,
    MistakeStatus? status,
    int? box,
    DateTime? nextReviewAt,
    DateTime? lastReviewedAt,
    bool clearLastReviewedAt = false,
    int? reviewCount,
    int? version,
    bool? isDeleted,
    DateTime? updatedAt,
    bool? isDirty,
  }) =>
      Mistake(
        id: id,
        subjectId: subjectId ?? this.subjectId,
        topicId: clearTopic ? null : topicId ?? this.topicId,
        title: title ?? this.title,
        question: question ?? this.question,
        myAnswer: myAnswer ?? this.myAnswer,
        correctAnswer: correctAnswer ?? this.correctAnswer,
        mistakeType: mistakeType ?? this.mistakeType,
        source: source ?? this.source,
        severity: severity ?? this.severity,
        fixNote: fixNote ?? this.fixNote,
        status: status ?? this.status,
        box: box ?? this.box,
        nextReviewAt: nextReviewAt ?? this.nextReviewAt,
        lastReviewedAt: clearLastReviewedAt ? null : lastReviewedAt ?? this.lastReviewedAt,
        reviewCount: reviewCount ?? this.reviewCount,
        version: version ?? this.version,
        isDeleted: isDeleted ?? this.isDeleted,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        isDirty: isDirty ?? this.isDirty,
      );
}
