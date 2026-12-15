import '../../core/utils/json_utils.dart';

class Topic {
  const Topic({
    required this.id,
    required this.subjectId,
    required this.name,
    this.version = 1,
    this.isDeleted = false,
    required this.createdAt,
    required this.updatedAt,
    this.isDirty = false,
  });

  factory Topic.fromJson(Map<String, dynamic> json) => Topic(
        id: json['id'] as String,
        subjectId: json['subjectId'] as String,
        name: json['name'] as String,
        version: json['version'] as int? ?? 1,
        isDeleted: json['isDeleted'] as bool? ?? false,
        createdAt: dateFromJson(json['createdAt'])!,
        updatedAt: dateFromJson(json['updatedAt'])!,
      );

  factory Topic.fromMap(Map<String, Object?> map) => Topic(
        id: map['id'] as String,
        subjectId: map['subjectId'] as String,
        name: map['name'] as String,
        version: map['version'] as int,
        isDeleted: boolFromDb(map['isDeleted']),
        createdAt: dateFromMillis(map['createdAt'])!,
        updatedAt: dateFromMillis(map['updatedAt'])!,
        isDirty: boolFromDb(map['isDirty']),
      );

  final String id;
  final String subjectId;
  final String name;
  final int version;
  final bool isDeleted;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDirty;

  Map<String, dynamic> toJson() => {'id': id, 'subjectId': subjectId, 'name': name};

  Map<String, Object?> toMap() => {
        'id': id,
        'subjectId': subjectId,
        'name': name,
        'version': version,
        'isDeleted': boolToDb(isDeleted),
        'createdAt': dateToMillis(createdAt),
        'updatedAt': dateToMillis(updatedAt),
        'isDirty': boolToDb(isDirty),
      };

  Topic copyWith({
    String? subjectId,
    String? name,
    int? version,
    bool? isDeleted,
    DateTime? updatedAt,
    bool? isDirty,
  }) =>
      Topic(
        id: id,
        subjectId: subjectId ?? this.subjectId,
        name: name ?? this.name,
        version: version ?? this.version,
        isDeleted: isDeleted ?? this.isDeleted,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        isDirty: isDirty ?? this.isDirty,
      );
}
