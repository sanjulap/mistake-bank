import 'subject.dart';

/// Mastery of one subject. Every mistake is new (box 1), learning (a higher
/// box) or mastered.
class SubjectMastery {
  const SubjectMastery({
    required this.subject,
    this.total = 0,
    this.mastered = 0,
    this.learning = 0,
    this.due = 0,
  });

  final Subject subject;
  final int total;
  final int mastered;
  final int learning;
  final int due;

  double get masteredRatio => total == 0 ? 0 : mastered / total;
  double get learningRatio => total == 0 ? 0 : learning / total;
}

class DashboardData {
  const DashboardData({
    this.dueCount = 0,
    this.nextDueAt,
    this.reviewedToday = 0,
    this.streakDays = 0,
    this.totalMistakes = 0,
    this.masteredCount = 0,
    this.subjects = const [],
  });

  final int dueCount;

  /// When the next mistake becomes due, if none are due now.
  final DateTime? nextDueAt;
  final int reviewedToday;

  /// Days in a row with at least one review, up to today (or yesterday, if
  /// nothing has been reviewed yet today).
  final int streakDays;
  final int totalMistakes;
  final int masteredCount;
  final List<SubjectMastery> subjects;

  bool get hasSubjects => subjects.isNotEmpty;
}
