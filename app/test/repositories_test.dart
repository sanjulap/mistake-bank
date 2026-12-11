import 'package:flutter_test/flutter_test.dart';
import 'package:mistake_bank/core/errors/app_exception.dart';
import 'package:mistake_bank/data/local/app_database.dart';
import 'package:mistake_bank/data/local/outbox_dao.dart';
import 'package:mistake_bank/data/models/enums.dart';
import 'package:mistake_bank/data/models/mistake_query.dart';
import 'package:mistake_bank/data/models/mistake_views.dart';
import 'package:mistake_bank/data/repositories/mistake_repository.dart';
import 'package:mistake_bank/data/repositories/subject_repository.dart';
import 'package:mistake_bank/services/change_bus.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late AppDatabase database;
  late ChangeBus bus;
  late SubjectRepository subjects;
  late MistakeRepository mistakes;
  const outbox = OutboxDao();

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    database = await AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfi);
    bus = ChangeBus();
    subjects = SubjectRepository(database: database, bus: bus);
    mistakes = MistakeRepository(database: database, bus: bus);
  });

  tearDown(() async {
    bus.dispose();
    await database.close();
  });

  Future<List<OutboxEntry>> queue() => outbox.all(database.db);

  /// Pretends the sync service has pushed everything: clears the queue and the dirty flags.
  Future<void> markSynced() async {
    await database.db.delete(AppDatabase.outbox);
    for (final t in [AppDatabase.subjects, AppDatabase.topics, AppDatabase.mistakes]) {
      await database.db.update(t, {'isDirty': 0});
    }
  }

  MistakeInput input(String subjectId, {String? topicId, String title = 'Forgot the half', MistakeType type = MistakeType.formula}) =>
      MistakeInput(
        subjectId: subjectId,
        topicId: topicId,
        title: title,
        question: 'Distance from rest?',
        correctAnswer: '1/2 at^2',
        mistakeType: type,
      );

  group('Subjects', () {
    test('create saves locally, queues a create and notifies listeners', () async {
      final events = <String>[];
      final sub = bus.changes.listen(events.add);
      final s = await subjects.createSubject(name: ' Physics ', colorHex: '#E91E63');
      await Future<void>.delayed(Duration.zero);

      expect(s.name, 'Physics');
      expect((await subjects.getSubjects()).single.isDirty, isTrue);
      final q = await queue();
      expect(q.single.operation, OutboxOperation.create);
      expect(q.single.payload!['name'], 'Physics');
      expect(events, ['subjects']);
      await sub.cancel();
    });

    test('rejects a duplicate name regardless of case', () async {
      await subjects.createSubject(name: 'Physics', colorHex: '#E91E63');
      expect(
        () => subjects.createSubject(name: 'PHYSICS', colorHex: '#E91E63'),
        throwsA(isA<AppException>().having((e) => e.isDuplicate, 'isDuplicate', isTrue)),
      );
    });

    test('an edit before sync is merged into the queued create', () async {
      final s = await subjects.createSubject(name: 'Physics', colorHex: '#E91E63');
      await subjects.updateSubject(s, name: 'Physics A/L', colorHex: '#E91E63');
      final q = await queue();
      expect(q.single.operation, OutboxOperation.create);
      expect(q.single.payload!['name'], 'Physics A/L');
    });

    test('repeated edits after sync keep one update with the original base version', () async {
      final s = await subjects.createSubject(name: 'Physics', colorHex: '#E91E63');
      await markSynced();
      final first = await subjects.updateSubject(s, name: 'Physics 2', colorHex: '#E91E63');
      await subjects.updateSubject(first, name: 'Physics 3', colorHex: '#E91E63');
      final q = await queue();
      expect(q.single.operation, OutboxOperation.update);
      expect(q.single.baseVersion, 1);
      expect(q.single.payload!['name'], 'Physics 3');
    });

    test('deleting an unsent subject removes it without queueing anything', () async {
      final s = await subjects.createSubject(name: 'Physics', colorHex: '#E91E63');
      await subjects.deleteSubject(s.id);
      expect(await queue(), isEmpty);
      expect(await database.db.query(AppDatabase.subjects), isEmpty);
    });

    test('deleting a synced subject queues one delete and removes its children locally', () async {
      final s = await subjects.createSubject(name: 'Physics', colorHex: '#E91E63');
      final t = await subjects.createTopic(s.id, 'Kinematics');
      await mistakes.create(input(s.id, topicId: t.id));
      await markSynced();
      await mistakes.create(input(s.id, title: 'Unsent mistake'));

      await subjects.deleteSubject(s.id);

      final q = await queue();
      expect(q.single.entity, OutboxEntity.subject);
      expect(q.single.operation, OutboxOperation.delete);
      expect(await subjects.getSubjects(), isEmpty);
      expect(await database.db.query(AppDatabase.mistakes), isEmpty);
      expect(await database.db.query(AppDatabase.topics), isEmpty);
    });

    test('summaries count topics, mistakes, due and mastered', () async {
      final s = await subjects.createSubject(name: 'Physics', colorHex: '#E91E63');
      await subjects.createTopic(s.id, 'Kinematics');
      final m1 = await mistakes.create(input(s.id));
      await mistakes.create(input(s.id, title: 'Second one'));
      await mistakes.setMastered(m1, true);

      final summary = (await subjects.getSummaries(now: DateTime.now().add(const Duration(days: 2)))).single;
      expect(summary.topicCount, 1);
      expect(summary.mistakeCount, 2);
      expect(summary.masteredCount, 1);
      expect(summary.dueCount, 1);
    });
  });

  group('Topics', () {
    test('names are unique within a subject only', () async {
      final physics = await subjects.createSubject(name: 'Physics', colorHex: '#E91E63');
      final maths = await subjects.createSubject(name: 'Maths', colorHex: '#3F51B5');
      await subjects.createTopic(physics.id, 'Vectors');
      await subjects.createTopic(maths.id, 'Vectors');
      expect(() => subjects.createTopic(physics.id, 'vectors'), throwsA(isA<AppException>()));
    });

    test('deleting a topic keeps its mistakes and clears their topic, including queued payloads', () async {
      final s = await subjects.createSubject(name: 'Physics', colorHex: '#E91E63');
      final t = await subjects.createTopic(s.id, 'Kinematics');
      await markSynced();
      final m = await mistakes.create(input(s.id, topicId: t.id));

      await subjects.deleteTopic(t.id);

      final detail = await mistakes.getDetail(m.id);
      expect(detail!.mistake.topicId, isNull);
      final mistakeEntry = (await queue()).firstWhere((e) => e.entity == OutboxEntity.mistake);
      expect(mistakeEntry.payload!['topicId'], isNull);
      final topicEntry = (await queue()).firstWhere((e) => e.entity == OutboxEntity.topic);
      expect(topicEntry.operation, OutboxOperation.delete);
    });
  });

  group('Mistakes', () {
    late String physicsId;
    late String mathsId;

    setUp(() async {
      physicsId = (await subjects.createSubject(name: 'Physics', colorHex: '#E91E63')).id;
      mathsId = (await subjects.createSubject(name: 'Maths', colorHex: '#3F51B5')).id;
    });

    test('new mistake starts in box 0 and is first due after one day', () async {
      final before = DateTime.now().toUtc();
      final m = await mistakes.create(input(physicsId));
      expect(m.box, 0);
      expect(m.nextReviewAt.difference(before).inHours, inInclusiveRange(23, 24));
    });

    test('queued payload holds content only', () async {
      await mistakes.create(input(physicsId));
      final payload = (await queue()).last.payload!;
      expect(payload.containsKey('box'), isFalse);
      expect(payload['mistakeType'], 'formula');
    });

    test('filters by subject, type, status and search', () async {
      final a = await mistakes.create(input(physicsId, title: 'Sign error in momentum', type: MistakeType.careless));
      await mistakes.create(input(mathsId, title: 'Chain rule', type: MistakeType.concept));
      await mistakes.create(input(mathsId, title: '50% discount trap', type: MistakeType.misread));
      await mistakes.setMastered(a, true);

      Future<List<String>> titles(MistakeQuery q) async =>
          (await mistakes.query(q)).map((i) => i.mistake.title).toList();

      expect(await titles(MistakeQuery(subjectId: physicsId)), ['Sign error in momentum']);
      expect(await titles(const MistakeQuery(type: MistakeType.concept)), ['Chain rule']);
      expect(await titles(const MistakeQuery(status: MistakeFilterStatus.mastered)), ['Sign error in momentum']);
      expect(await titles(const MistakeQuery(search: 'chain')), ['Chain rule']);
      expect(await titles(const MistakeQuery(search: '50%')), ['50% discount trap']);
      expect(await titles(const MistakeQuery(search: '%')), ['50% discount trap']);
    });

    test('due filter only shows active mistakes whose review time has passed', () async {
      await mistakes.create(input(physicsId));
      expect(await mistakes.query(const MistakeQuery(status: MistakeFilterStatus.due)), isEmpty);
      final later = DateTime.now().add(const Duration(days: 2));
      expect(await mistakes.query(const MistakeQuery(status: MistakeFilterStatus.due), now: later), hasLength(1));
    });

    test('list items carry subject and topic names', () async {
      final t = await subjects.createTopic(physicsId, 'Kinematics');
      await mistakes.create(input(physicsId, topicId: t.id));
      final item = (await mistakes.query(const MistakeQuery())).single;
      expect(item.subjectName, 'Physics');
      expect(item.topicName, 'Kinematics');
    });

    test('reactivating a mastered mistake makes it due now', () async {
      final m = await mistakes.create(input(physicsId));
      final mastered = await mistakes.setMastered(m, true);
      final active = await mistakes.setMastered(mastered, false);
      expect(active.status, MistakeStatus.active);
      expect(active.isDueAt(DateTime.now().add(const Duration(seconds: 1))), isTrue);
    });

    test('deleting a synced mistake soft-deletes it and queues a delete', () async {
      final m = await mistakes.create(input(physicsId));
      await markSynced();
      await mistakes.delete(m.id);
      expect(await mistakes.getDetail(m.id), isNull);
      final row = (await database.db.query(AppDatabase.mistakes, where: 'id = ?', whereArgs: [m.id])).single;
      expect(row['isDeleted'], 1);
      expect((await queue()).single.operation, OutboxOperation.delete);
    });
  });
}
