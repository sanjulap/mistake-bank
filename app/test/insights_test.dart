import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mistake_bank/core/network/api_client.dart';
import 'package:mistake_bank/data/local/app_database.dart';
import 'package:mistake_bank/data/models/enums.dart';
import 'package:mistake_bank/data/models/mistake.dart';
import 'package:mistake_bank/data/models/mistake_views.dart';
import 'package:mistake_bank/data/remote/sync_api.dart';
import 'package:mistake_bank/data/repositories/mistake_repository.dart';
import 'package:mistake_bank/data/repositories/review_repository.dart';
import 'package:mistake_bank/data/repositories/stats_repository.dart';
import 'package:mistake_bank/data/repositories/subject_repository.dart';
import 'package:mistake_bank/data/repositories/sync_repository.dart';
import 'package:mistake_bank/services/change_bus.dart';
import 'package:mistake_bank/services/connectivity_service.dart';
import 'package:mistake_bank/services/sync_service.dart';
import 'package:mistake_bank/services/token_storage.dart';
import 'package:mistake_bank/viewmodels/insights_viewmodel.dart';
import 'package:mistake_bank/views/screens/insights_screen.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late AppDatabase database;
  late ChangeBus bus;
  late SubjectRepository subjects;
  late MistakeRepository mistakes;
  late ReviewRepository reviews;
  late StatsRepository stats;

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
    stats = StatsRepository(database: database, bus: bus);
  });

  tearDown(() async {
    bus.dispose();
    await database.close();
  });

  Future<Mistake> log(String subjectId, MistakeType type, {String? topicId, String title = 'A mistake'}) =>
      mistakes.create(MistakeInput(
        subjectId: subjectId,
        topicId: topicId,
        title: title,
        question: 'Question?',
        correctAnswer: 'Answer',
        mistakeType: type,
      ));

  group('Mistake types', () {
    test('are counted largest first and can be limited to one subject', () async {
      final physics = await subjects.createSubject(name: 'Physics', colorHex: '#E91E63');
      final maths = await subjects.createSubject(name: 'Maths', colorHex: '#3F51B5');
      await log(physics.id, MistakeType.careless);
      await log(physics.id, MistakeType.careless);
      await log(physics.id, MistakeType.formula);
      await log(maths.id, MistakeType.concept);

      final all = await stats.getInsights();
      expect((all.types.first.type, all.types.first.count), (MistakeType.careless, 2));
      expect(all.types.skip(1).map((t) => t.type), unorderedEquals([MistakeType.formula, MistakeType.concept]));
      expect(all.totalMistakes, 4);

      final mathsOnly = await stats.getInsights(subjectId: maths.id);
      expect(mathsOnly.types.single.type, MistakeType.concept);
    });
  });

  group('Weakest topics', () {
    test('rank by active mistakes, then recent misses, and leave out mastered topics', () async {
      final physics = await subjects.createSubject(name: 'Physics', colorHex: '#E91E63');
      final kinematics = await subjects.createTopic(physics.id, 'Kinematics');
      final waves = await subjects.createTopic(physics.id, 'Waves');
      final optics = await subjects.createTopic(physics.id, 'Optics');

      await log(physics.id, MistakeType.careless, topicId: kinematics.id);
      await log(physics.id, MistakeType.careless, topicId: kinematics.id);
      final w = await log(physics.id, MistakeType.concept, topicId: waves.id);
      await log(physics.id, MistakeType.concept);
      final o = await log(physics.id, MistakeType.misread, topicId: optics.id);
      await mistakes.setMastered(o, true);

      final now = DateTime.now();
      await reviews.record(w.id, ReviewResult.missed, at: now.subtract(const Duration(days: 2)));

      final topics = (await stats.getInsights(now: now)).weakTopics;
      expect(topics.map((t) => t.topicName), ['Kinematics', 'Waves', null]);
      expect(topics.first.active, 2);
      expect(topics[1].recentMisses, 1);
      expect(topics.last.subjectName, 'Physics', reason: 'mistakes without a topic are grouped per subject');
    });
  });

  group('Reviews per week', () {
    test('are grouped into Monday-to-Sunday weeks, oldest first', () async {
      final physics = await subjects.createSubject(name: 'Physics', colorHex: '#E91E63');
      final m = await log(physics.id, MistakeType.careless);
      final wednesday = DateTime(2026, 12, 16, 12);

      await reviews.record(m.id, ReviewResult.got, at: DateTime(2026, 12, 14, 9));
      await reviews.record(m.id, ReviewResult.missed, at: DateTime(2026, 12, 15, 9));
      await reviews.record(m.id, ReviewResult.partly, at: DateTime(2026, 12, 13, 23));
      await reviews.record(m.id, ReviewResult.got, at: DateTime(2026, 10, 1));

      final data = await stats.getInsights(now: wednesday);
      expect(data.weeks, hasLength(8));
      expect(data.weeks.last.weekStart, DateTime(2026, 12, 14));
      expect(data.weeks.first.weekStart, DateTime(2026, 10, 26));
      expect((data.weeks.last.got, data.weeks.last.missed), (1, 1));
      expect(data.weeks[6].partly, 1, reason: 'Sunday belongs to the week before');
      expect(data.totalReviews, 3, reason: 'reviews older than 8 weeks are left out');
      expect(data.recallRate, closeTo(1 / 3, 0.001));
    });

    test('weekStart is the Monday of the same week', () {
      expect(StatsRepository.weekStart(DateTime(2026, 12, 20, 18)), DateTime(2026, 12, 14));
      expect(StatsRepository.weekStart(DateTime(2026, 12, 14)), DateTime(2026, 12, 14));
    });
  });

  test('the ViewModel goes back to all subjects when the chosen one is deleted', () async {
    final physics = await subjects.createSubject(name: 'Physics', colorHex: '#E91E63');
    await log(physics.id, MistakeType.careless);
    final vm = InsightsViewModel(stats, subjects);
    await vm.load();
    vm.setSubject(physics.id);
    await vm.load();
    expect(vm.subjectId, physics.id);

    await subjects.deleteSubject(physics.id);
    await vm.load();
    expect(vm.subjectId, isNull);
    vm.dispose();
  });

  testWidgets('InsightsScreen shows the three sections', (tester) async {
    final syncService = SyncService(
      repository: SyncRepository(database: database, bus: bus),
      api: SyncApi(ApiClient(tokenStorage: TokenStorage(), baseUrl: 'http://localhost:1')),
      bus: bus,
      connectivity: ConnectivityService(),
    );

    await tester.runAsync(() async {
      final physics = await subjects.createSubject(name: 'Physics', colorHex: '#E91E63');
      final topic = await subjects.createTopic(physics.id, 'Kinematics');
      final m = await log(physics.id, MistakeType.careless, topicId: topic.id);
      await reviews.record(m.id, ReviewResult.got);

      await tester.pumpWidget(MultiProvider(
        providers: [
          Provider.value(value: stats),
          Provider.value(value: subjects),
          ChangeNotifierProvider.value(value: syncService),
        ],
        child: const MaterialApp(home: InsightsScreen()),
      ));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    expect(find.text('Why you make mistakes'), findsOneWidget);
    expect(find.text('100% are careless: knew it, slipped up.'), findsOneWidget);
    expect(find.text('Kinematics'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Reviews per week'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('1 review in 8 weeks · 100% got it'), findsOneWidget);
    syncService.dispose();
  });
}
