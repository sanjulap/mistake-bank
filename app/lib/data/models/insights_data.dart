import 'enums.dart';

class TypeShare {
  const TypeShare(this.type, this.count);

  final MistakeType type;
  final int count;
}

/// A topic (or the mistakes of a subject that have no topic) ranked by how
/// many of its mistakes are still being learned.
class TopicWeakness {
  const TopicWeakness({
    required this.subjectId,
    required this.subjectName,
    required this.subjectColorHex,
    this.topicId,
    this.topicName,
    this.active = 0,
    this.total = 0,
    this.recentMisses = 0,
  });

  final String subjectId;
  final String subjectName;
  final String subjectColorHex;
  final String? topicId;
  final String? topicName;
  final int active;
  final int total;

  /// "Missed" ratings in the last [InsightsData.missWindowDays] days.
  final int recentMisses;
}

class WeekReviews {
  const WeekReviews(this.weekStart, {this.got = 0, this.partly = 0, this.missed = 0});

  /// Monday of the week, local time.
  final DateTime weekStart;
  final int got;
  final int partly;
  final int missed;

  int get total => got + partly + missed;
}

class InsightsData {
  const InsightsData({
    this.types = const [],
    this.weakTopics = const [],
    this.weeks = const [],
  });

  static const int missWindowDays = 30;

  /// Mistake count per type, largest first. Types with no mistakes are left out.
  final List<TypeShare> types;
  final List<TopicWeakness> weakTopics;

  /// Oldest week first.
  final List<WeekReviews> weeks;

  int get totalMistakes => types.fold(0, (sum, t) => sum + t.count);
  int get totalReviews => weeks.fold(0, (sum, w) => sum + w.total);
  int get totalGot => weeks.fold(0, (sum, w) => sum + w.got);

  /// Share of reviews rated "Got it" over the weeks shown, or null with no reviews.
  double? get recallRate => totalReviews == 0 ? null : totalGot / totalReviews;
}
