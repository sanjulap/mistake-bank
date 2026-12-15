import 'package:flutter_test/flutter_test.dart';
import 'package:mistake_bank/data/models/enums.dart';
import 'package:mistake_bank/data/models/mistake.dart';
import 'package:mistake_bank/data/models/review_attempt.dart';
import 'package:mistake_bank/data/models/subject.dart';

void main() {
  final mistakeJson = <String, dynamic>{
    'id': '7d0f1d2e-0000-4000-8000-000000000001',
    'subjectId': '7d0f1d2e-0000-4000-8000-000000000002',
    'topicId': null,
    'title': 'Forgot the half',
    'question': 'Distance from rest?',
    'myAnswer': 'at^2',
    'correctAnswer': '1/2 at^2',
    'mistakeType': 'formula',
    'source': 'Past paper 2023',
    'severity': 3,
    'fixNote': 'Integrate v = at',
    'status': 'active',
    'box': 2,
    'nextReviewAt': '2026-12-15T08:00:00.000Z',
    'lastReviewedAt': '2026-12-11T08:00:00.000Z',
    'reviewCount': 2,
    'version': 4,
    'isDeleted': false,
    'createdAt': '2026-12-01T08:00:00.000Z',
    'updatedAt': '2026-12-11T08:00:00.000Z',
  };

  group('Mistake', () {
    test('parses API JSON', () {
      final m = Mistake.fromJson(mistakeJson);
      expect(m.mistakeType, MistakeType.formula);
      expect(m.topicId, isNull);
      expect(m.box, 2);
      expect(m.nextReviewAt, DateTime.utc(2026, 12, 15, 8));
      expect(m.nextReviewAt.isUtc, isTrue);
    });

    test('survives a database round trip', () {
      final m = Mistake.fromJson(mistakeJson).copyWith(isDirty: true);
      final back = Mistake.fromMap(m.toMap());
      expect(back.toMap(), m.toMap());
      expect(back.isDirty, isTrue);
    });

    test('payload holds content only, not the review schedule', () {
      final payload = Mistake.fromJson(mistakeJson).toJson();
      expect(payload.containsKey('box'), isFalse);
      expect(payload.containsKey('nextReviewAt'), isFalse);
      expect(payload.containsKey('version'), isFalse);
      expect(payload['mistakeType'], 'formula');
    });

    test('is due only when active and the review time has passed', () {
      final m = Mistake.fromJson(mistakeJson);
      expect(m.isDueAt(DateTime.utc(2026, 12, 14)), isFalse);
      expect(m.isDueAt(DateTime.utc(2026, 12, 15, 8)), isTrue);
      expect(m.copyWith(status: MistakeStatus.mastered).isDueAt(DateTime.utc(2027)), isFalse);
    });

    test('copyWith can clear the topic', () {
      final m = Mistake.fromJson({...mistakeJson, 'topicId': 'abc'});
      expect(m.copyWith(clearTopic: true).topicId, isNull);
      expect(m.copyWith(title: 'New').topicId, 'abc');
    });

    test('unknown mistake type falls back to other', () {
      expect(MistakeType.fromName('nonsense'), MistakeType.other);
    });
  });

  group('Subject', () {
    test('keeps a null exam date through JSON and the database', () {
      final s = Subject.fromJson({
        'id': 's1',
        'name': 'Physics',
        'colorHex': '#E91E63',
        'examDate': null,
        'version': 1,
        'isDeleted': false,
        'createdAt': '2026-12-01T08:00:00.000Z',
        'updatedAt': '2026-12-01T08:00:00.000Z',
      });
      expect(s.toJson()['examDate'], isNull);
      expect(Subject.fromMap(s.toMap()).examDate, isNull);
    });
  });

  group('ReviewAttempt', () {
    test('parses before/after schedule fields', () {
      final r = ReviewAttempt.fromJson({
        'id': 'r1',
        'mistakeId': 'm1',
        'result': 'got',
        'reviewedAt': '2026-12-11T08:00:00.000Z',
        'boxBefore': 5,
        'boxAfter': 5,
        'statusBefore': 'active',
        'statusAfter': 'mastered',
        'nextReviewAtBefore': '2026-12-11T07:00:00.000Z',
        'lastReviewedAtBefore': null,
        'version': 1,
        'isDeleted': false,
        'createdAt': '2026-12-11T08:00:00.000Z',
        'updatedAt': '2026-12-11T08:00:00.000Z',
      });
      expect(r.result, ReviewResult.got);
      expect(r.statusAfter, MistakeStatus.mastered);
      expect(ReviewAttempt.fromMap(r.toMap()).toMap(), r.toMap());
    });
  });
}
