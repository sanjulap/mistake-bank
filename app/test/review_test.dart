import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mistake_bank/core/constants/srs.dart';
import 'package:mistake_bank/core/errors/app_exception.dart';
import 'package:mistake_bank/data/local/app_database.dart';
import 'package:mistake_bank/data/local/outbox_dao.dart';
import 'package:mistake_bank/data/models/enums.dart';
import 'package:mistake_bank/data/models/mistake.dart';
import 'package:mistake_bank/data/models/mistake_views.dart';
import 'package:mistake_bank/data/models/sync_models.dart';
import 'package:mistake_bank/data/remote/sync_api.dart';
import 'package:mistake_bank/data/repositories/mistake_repository.dart';
import 'package:mistake_bank/data/repositories/review_repository.dart';
import 'package:mistake_bank/data/repositories/stats_repository.dart';
import 'package:mistake_bank/data/repositories/subject_repository.dart';
import 'package:mistake_bank/data/repositories/sync_repository.dart';
import 'package:mistake_bank/services/change_bus.dart';
import 'package:mistake_bank/services/connectivity_service.dart';
import 'package:mistake_bank/services/sync_service.dart';
import 'package:mistake_bank/viewmodels/review_session_viewmodel.dart';
import 'package:mistake_bank/views/widgets/mastery_ring.dart';
import 'package:mistake_bank/views/widgets/review_flip_card.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A small in-memory server: keeps the records it was sent and applies
/// reviews with the same Leitner rules as the API.
class FakeServer implements SyncApi {
  final Map<String, Map<String, dynamic>> records = {};
  final Map<String, Map<String, dynamic>> reviews = {};
  final List<OutboxEntry> pushed = [];
  AppException? Function(OutboxEntry entry)? failWith;
  Future<void> Function(OutboxEntry entry)? beforeReply;

  String get _now => DateTime.now().toUtc().toIso8601String();

  @override
  Future<Map<String, dynamic>> push(OutboxEntry entry) async {
    pushed.add(entry);
    final error = failWith?.call(entry);
    if (error != null) throw error;
    await beforeReply?.call(entry);

    if (entry.entity != OutboxEntity.review) {
      final copy = {
        'status': 'active',
        'box': 0,
        'nextReviewAt': Srs.nextReviewAt(DateTime.now(), 0).toIso8601String(),
        'reviewCount': 0,
        ...?entry.payload,
        'id': entry.entityId,
        'version': (entry.baseVersion ?? 0) + 1,
        'isDeleted': entry.operation == OutboxOperation.delete,
        'createdAt': _now,
        'updatedAt': _now,
      };
      records[entry.entityId] = copy;
      return copy;
    }

    if (entry.operation == OutboxOperation.create) {
      final mistake = records[entry.payload!['mistakeId']]!;
      final box = mistake['box'] as int;
      final status = MistakeStatus.fromName(mistake['status'] as String);
      final next = Srs.nextState(box, status, ReviewResult.fromName(entry.payload!['result'] as String));
      final review = {
        ...entry.payload!,
        'boxBefore': box,
        'boxAfter': next.box,
        'statusBefore': status.name,
        'statusAfter': next.status.name,
        'nextReviewAtBefore': mistake['nextReviewAt'],
        'version': 1,
        'isDeleted': false,
        'createdAt': _now,
        'updatedAt': _now,
      };
      reviews[entry.entityId] = review;
      mistake
        ..['box'] = next.box
        ..['status'] = next.status.name
        ..['nextReviewAt'] = Srs.nextReviewAt(DateTime.parse(entry.payload!['reviewedAt'] as String), next.box)
            .toIso8601String()
        ..['lastReviewedAt'] = entry.payload!['reviewedAt']
        ..['reviewCount'] = (mistake['reviewCount'] as int) + 1;
      return {'review': review, 'mistake': {...mistake}};
    }

    final review = reviews[entry.entityId]!..['isDeleted'] = true;
    final mistake = records[review['mistakeId']]!
      ..['box'] = review['boxBefore']
      ..['status'] = review['statusBefore']
      ..['nextReviewAt'] = review['nextReviewAtBefore']
      ..['reviewCount'] = (records[review['mistakeId']]!['reviewCount'] as int) - 1;
    return {'review': review, 'mistake': {...mistake}};
  }

  @override
  Future<Map<String, dynamic>> fetch(String entity, String id) async {
    final record = records[id];
    if (record == null) throw const AppException(code: 'NOT_FOUND', message: 'Not found', statusCode: 404);
    return {...record};
  }

  @override
  Future<List<Map<String, dynamic>>> reviewsOf(String mistakeId) async =>
      reviews.values.where((r) => r['mistakeId'] == mistakeId && r['isDeleted'] != true).toList();

  @override
  Future<SyncChanges> changes(DateTime? since) async =>
      SyncChanges(serverTime: DateTime.now().toUtc(), fullSync: since == null);
}

void main() {
  late AppDatabase database;
  late ChangeBus bus;
  late SubjectRepository subjects;
  late MistakeRepository mistakes;
  late ReviewRepository reviews;
  late SyncRepository syncRepo;
  late FakeServer server;
  late SyncService service;
  const outbox = OutboxDao();

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
  });

  setUp(() async {
    database = await AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfi);
    bus = ChangeBus();
    subjects = SubjectRepository(database: database, bus: bus);
    mistakes = MistakeRepository(database: database, bus: bus);
    reviews = ReviewRepository(database: database, bus: bus);
    syncRepo = SyncRepository(database: database, bus: bus);
    server = FakeServer();
    service = SyncService(
      repository: syncRepo,
      api: server,
      bus: bus,
      connectivity: ConnectivityService(),
      changeDelay: const Duration(hours: 1),
      interval: const Duration(hours: 1),
    );
  });

  tearDown(() async {
    service.stop();
    bus.dispose();
    await database.close();
  });

  Future<List<OutboxEntry>> queue() => outbox.all(database.db);

  Future<Mistake> mistake(String id) async => (await mistakes.getDetail(id))!.mistake;

  Future<Mistake> newMistake({String title = 'Forgot the half'}) async {
    final existing = await subjects.getSubjects();
    final subjectId =
        existing.isEmpty ? (await subjects.createSubject(name: 'Physics', colorHex: '#E91E63')).id : existing.first.id;
    return mistakes.create(MistakeInput(
      subjectId: subjectId,
      title: title,
      question: 'Distance from rest?',
      correctAnswer: '1/2 at^2',
      mistakeType: MistakeType.formula,
    ));
  }

  /// Runs one full sync through the service (push, then pull).
  Future<SyncReport?> sync() async {
    await service.start();
    return service.sync();
  }

  group('Leitner rules', () {
    test('got moves up a box, partly stays, missed goes back to the start', () {
      expect(Srs.nextState(2, MistakeStatus.active, ReviewResult.got), (box: 3, status: MistakeStatus.active));
      expect(Srs.nextState(2, MistakeStatus.active, ReviewResult.partly), (box: 2, status: MistakeStatus.active));
      expect(Srs.nextState(4, MistakeStatus.active, ReviewResult.missed), (box: 0, status: MistakeStatus.active));
    });

    test('got in the last box masters the mistake', () {
      expect(Srs.nextState(5, MistakeStatus.active, ReviewResult.got), (box: 5, status: MistakeStatus.mastered));
    });
  });

  group('Recording reviews', () {
    test('moves the mistake to its next box and queues the review', () async {
      final m = await newMistake();
      final at = DateTime.utc(2026, 12, 14, 10);
      final review = await reviews.record(m.id, ReviewResult.got, at: at);

      final updated = await mistake(m.id);
      expect(updated.box, 1);
      expect(updated.reviewCount, 1);
      expect(updated.nextReviewAt, at.add(const Duration(days: 2)));
      expect(updated.lastReviewedAt, at);
      expect(updated.version, m.version, reason: 'reviews do not change the edit version');

      final entry = (await queue()).last;
      expect(entry.entity, OutboxEntity.review);
      expect(entry.operation, OutboxOperation.create);
      expect(entry.payload, {'id': review.id, 'mistakeId': m.id, 'result': 'got', 'reviewedAt': at.toIso8601String()});
    });

    test('undoing an unsent review restores the schedule and sends nothing', () async {
      final m = await mistake((await newMistake()).id);
      final review = await reviews.record(m.id, ReviewResult.missed);
      await reviews.undo(review.id);

      final restored = await mistake(m.id);
      expect(restored.box, m.box);
      expect(restored.nextReviewAt, m.nextReviewAt);
      expect(restored.lastReviewedAt, isNull);
      expect(restored.reviewCount, 0);
      expect((await queue()).where((e) => e.entity == OutboxEntity.review), isEmpty);
      expect((await mistakes.getDetail(m.id))!.reviews, isEmpty);
    });

    test('undoing a sent review queues an undo for the server', () async {
      final m = await newMistake();
      await sync();
      final review = await reviews.record(m.id, ReviewResult.got);
      await sync();
      await reviews.undo(review.id);

      final entry = (await queue()).single;
      expect(entry.operation, OutboxOperation.delete);
      expect(entry.payload, {'mistakeId': m.id});
      expect((await mistake(m.id)).box, 0);
    });

    test('only the most recent review can be undone', () async {
      final m = await newMistake();
      final first = await reviews.record(m.id, ReviewResult.got, at: DateTime.utc(2026, 12, 1));
      await reviews.record(m.id, ReviewResult.got, at: DateTime.utc(2026, 12, 3));

      expect(() => reviews.undo(first.id), throwsA(isA<ReviewException>()));
    });
  });

  group('Review sync', () {
    test('a sent review stores the server copy and its schedule', () async {
      final m = await newMistake();
      await reviews.record(m.id, ReviewResult.got);
      final report = await sync();

      expect(report!.sent, 3);
      expect(await queue(), isEmpty);
      final detail = (await mistakes.getDetail(m.id))!;
      expect(detail.reviews.single.isDirty, isFalse);
      expect(detail.mistake.box, 1);
      expect(detail.mistake.reviewCount, 1);
    });

    test('a pull keeps the schedule of a mistake with a review waiting to be sent', () async {
      final m = await newMistake();
      await sync();
      await reviews.record(m.id, ReviewResult.got);

      final fromServer = {...server.records[m.id]!, 'title': 'Edited on the tablet', 'version': 2};
      await syncRepo.applyChanges(SyncChanges(serverTime: DateTime.now().toUtc(), fullSync: false, mistakes: [fromServer]));

      final local = await mistake(m.id);
      expect(local.title, 'Edited on the tablet');
      expect(local.box, 1, reason: 'the queued review already moved it');
      expect(local.reviewCount, 1);
    });

    test('a review of a mistake deleted on the server is dropped', () async {
      final m = await newMistake();
      await sync();
      await reviews.record(m.id, ReviewResult.got);
      server.failWith = (e) => e.entity == OutboxEntity.review
          ? const AppException(code: 'NOT_FOUND', message: 'Mistake not found', statusCode: 404)
          : null;

      final report = await sync();
      expect(report!.droppedEdits, 1);
      expect(await queue(), isEmpty);
    });

    test('an undo refused by the server brings back the server reviews', () async {
      final m = await newMistake();
      await sync();
      final review = await reviews.record(m.id, ReviewResult.got);
      await sync();
      await reviews.undo(review.id);
      server.failWith = (e) => e.operation == OutboxOperation.delete
          ? const AppException(code: 'CONFLICT', message: 'Only the most recent review can be undone', statusCode: 409)
          : null;

      final report = await sync();
      expect(report!.droppedEdits, 1);
      final detail = (await mistakes.getDetail(m.id))!;
      expect(detail.reviews.single.id, review.id);
      expect(detail.mistake.box, 1);
    });

    test('a review undone while it is being sent is undone on the server too', () async {
      final m = await newMistake();
      await sync();
      final review = await reviews.record(m.id, ReviewResult.got);
      server.beforeReply = (entry) async {
        if (entry.entity != OutboxEntity.review) return;
        server.beforeReply = null;
        await reviews.undo(review.id);
      };

      final entry = (await syncRepo.nextEntry())!;
      await syncRepo.markSent(entry, await server.push(entry));

      final q = await queue();
      expect(q.single.operation, OutboxOperation.delete);
      expect(q.single.entityId, review.id);
      expect((await mistake(m.id)).box, 0);
    });
  });

  group('Dashboard figures', () {
    test('counts due, mastered and learning mistakes per subject', () async {
      final a = await newMistake(title: 'Due one');
      final b = await newMistake(title: 'Learning one');
      await reviews.record(b.id, ReviewResult.got);
      await mistakes.setMastered(await mistake((await newMistake(title: 'Mastered one')).id), true);

      final stats = StatsRepository(database: database, bus: bus);
      final data = await stats.getDashboard(now: a.nextReviewAt.add(const Duration(minutes: 1)));
      final physics = data.subjects.single;
      expect(data.totalMistakes, 3);
      expect(physics.mastered, 1);
      expect(physics.learning, 1);
      expect(data.dueCount, 1, reason: 'only the untouched mistake is due after one day');
      expect((await stats.getDashboard()).reviewedToday, 1);
    });

    test('a streak counts days in a row and survives until today is done', () {
      final today = DateTime(2026, 12, 14);
      final days = {DateTime(2026, 12, 13), DateTime(2026, 12, 12), DateTime(2026, 12, 10)};
      expect(StatsRepository.streakFrom(days, today), 2);
      expect(StatsRepository.streakFrom({...days, today}, today), 3);
      expect(StatsRepository.streakFrom({DateTime(2026, 12, 11)}, today), 0);
    });
  });

  group('Review session', () {
    test('rates each due card, can undo, and finishes with a tally', () async {
      final m1 = await newMistake(title: 'First');
      await newMistake(title: 'Second');
      final vm = ReviewSessionViewModel(mistakes: mistakes, reviews: reviews);
      await vm.load(now: m1.nextReviewAt.add(const Duration(hours: 1)));
      expect(vm.total, 2);

      expect(await vm.rate(ReviewResult.got), isNull);
      expect(vm.position, 0, reason: 'a card must be turned before it is rated');

      vm.flip();
      await vm.rate(ReviewResult.got);
      expect(vm.position, 1);
      expect(vm.isFlipped, isFalse);

      await vm.undo();
      expect(vm.position, 0);
      expect(vm.isFlipped, isTrue);
      expect((await mistake(m1.id)).box, 0);

      await vm.rate(ReviewResult.missed);
      vm.flip();
      await vm.rate(ReviewResult.partly);
      expect(vm.isFinished, isTrue);
      expect(vm.count(ReviewResult.missed), 1);
      expect(vm.count(ReviewResult.partly), 1);
      expect(vm.count(ReviewResult.got), 0);
      vm.dispose();
    });
  });

  group('Widgets', () {
    testWidgets('ReviewFlipCard shows the back after it is flipped', (tester) async {
      Widget card(bool flipped) => MaterialApp(
            home: Scaffold(
              body: ReviewFlipCard(isFlipped: flipped, front: const Text('Question'), back: const Text('Answer')),
            ),
          );

      await tester.pumpWidget(card(false));
      expect(find.text('Question'), findsOneWidget);
      expect(find.text('Answer'), findsNothing);

      await tester.pumpWidget(card(true));
      await tester.pumpAndSettle();
      expect(find.text('Answer'), findsOneWidget);
      expect(find.text('Question'), findsNothing);
    });

    testWidgets('MasteryRing paints and describes the mastered share', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: MasteryRing(mastered: 0.4, learning: 0.3, color: Colors.teal, center: Text('40%'))),
      ));
      await tester.pumpAndSettle();

      expect(find.text('40%'), findsOneWidget);
      expect(find.bySemanticsLabel('40% mastered'), findsOneWidget);
    });
  });
}
