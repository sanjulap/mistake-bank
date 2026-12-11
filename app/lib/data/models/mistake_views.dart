import 'enums.dart';
import 'mistake.dart';
import 'review_attempt.dart';
import 'subject.dart';
import 'topic.dart';

/// Content fields entered on the add/edit form.
class MistakeInput {
  const MistakeInput({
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
  });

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
}

/// A mistake with the subject and topic details a list row needs.
class MistakeListItem {
  const MistakeListItem({
    required this.mistake,
    required this.subjectName,
    required this.subjectColorHex,
    this.topicName,
  });

  final Mistake mistake;
  final String subjectName;
  final String subjectColorHex;
  final String? topicName;
}

class MistakeDetail {
  const MistakeDetail({required this.mistake, required this.subject, this.topic, this.reviews = const []});

  final Mistake mistake;
  final Subject subject;
  final Topic? topic;
  final List<ReviewAttempt> reviews;
}
