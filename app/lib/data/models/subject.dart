import '../../core/utils/json_utils.dart';

class Subject {
  const Subject({
    required this.id,
    required this.name,
    this.colorHex = '#3F51B5',
    this.examDate,
    this.version = 1,
    this.isDeleted = false,
    required this.createdAt,
    required this.updatedAt,
    this.isDirty = false,
  });

  factory Subject.fromJson(Map<String, dynamic> json) => Subject(
        id: json['id'] as String,
        name: json['name'] as String,
        colorHex: json['colorHex'] as String? ?? '#3F51B5',
        examDate: dateFromJson(json['examDate']),
        version: json['version'] as int? ?? 1,
        isDeleted: json['isDeleted'] as bool? ?? false,
        createdAt: dateFromJson(json['createdAt'])!,
        updatedAt: dateFromJson(json['updatedAt'])!,
      );

  factory Subject.fromMap(Map<String, Object?> map) => Subject(
        id: map['id'] as String,
        name: map['name'] as String,
        colorHex: map['colorHex'] as String,
        examDate: dateFromMillis(map['examDate']),
        version: map['version'] as int,
        isDeleted: boolFromDb(map['isDeleted']),
        createdAt: dateFromMillis(map['createdAt'])!,
        updatedAt: dateFromMillis(map['updatedAt'])!,
        isDirty: boolFromDb(map['isDirty']),
      );

  final String id;
  final String name;
  final String colorHex;
  final DateTime? examDate;
  final int version;
  final bool isDeleted;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// True while a local change is waiting to be pushed to the server.
  final bool isDirty;

  /// Fields the API accepts on create/update.
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'colorHex': colorHex,
        'examDate': dateToJson(examDate),
      };

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'colorHex': colorHex,
        'examDate': dateToMillis(examDate),
        'version': version,
        'isDeleted': boolToDb(isDeleted),
        'createdAt': dateToMillis(createdAt),
        'updatedAt': dateToMillis(updatedAt),
        'isDirty': boolToDb(isDirty),
      };

  Subject copyWith({
    String? name,
    String? colorHex,
    DateTime? examDate,
    bool clearExamDate = false,
    int? version,
    bool? isDeleted,
    DateTime? updatedAt,
    bool? isDirty,
  }) =>
      Subject(
        id: id,
        name: name ?? this.name,
        colorHex: colorHex ?? this.colorHex,
        examDate: clearExamDate ? null : examDate ?? this.examDate,
        version: version ?? this.version,
        isDeleted: isDeleted ?? this.isDeleted,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        isDirty: isDirty ?? this.isDirty,
      );
}
