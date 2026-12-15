import 'subject.dart';
import 'topic.dart';

class SubjectSummary {
  const SubjectSummary({
    required this.subject,
    this.topicCount = 0,
    this.mistakeCount = 0,
    this.dueCount = 0,
    this.masteredCount = 0,
  });

  final Subject subject;
  final int topicCount;
  final int mistakeCount;
  final int dueCount;
  final int masteredCount;

  double get masteredRatio => mistakeCount == 0 ? 0 : masteredCount / mistakeCount;
}

class TopicSummary {
  const TopicSummary({required this.topic, this.mistakeCount = 0});

  final Topic topic;
  final int mistakeCount;
}
