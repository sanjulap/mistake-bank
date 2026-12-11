DateTime? dateFromJson(Object? value) {
  if (value == null) return null;
  return DateTime.parse(value as String).toUtc();
}

String? dateToJson(DateTime? value) => value?.toUtc().toIso8601String();

int? dateToMillis(DateTime? value) => value?.millisecondsSinceEpoch;

DateTime? dateFromMillis(Object? value) =>
    value == null ? null : DateTime.fromMillisecondsSinceEpoch(value as int, isUtc: true);

bool boolFromDb(Object? value) => value == 1 || value == true;

int boolToDb(bool value) => value ? 1 : 0;
