import 'package:flutter_test/flutter_test.dart';
import 'package:mistake_bank/core/errors/app_exception.dart';
import 'package:mistake_bank/data/local/app_database.dart';
import 'package:mistake_bank/data/local/outbox_dao.dart';
import 'package:mistake_bank/data/models/enums.dart';
import 'package:mistake_bank/data/models/mistake_views.dart';
import 'package:mistake_bank/data/models/sync_models.dart';
import 'package:mistake_bank/data/remote/sync_api.dart';
import 'package:mistake_bank/data/repositories/mistake_repository.dart';
import 'package:mistake_bank/data/repositories/subject_repository.dart';
import 'package:mistake_bank/data/repositories/sync_repository.dart';
import 'package:mistake_bank/services/change_bus.dart';
import 'package:mistake_bank/services/connectivity_service.dart';
import 'package:mistake_bank/services/sync_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Stands in for the API. Each push is answered by [onPush]; by default the
/// server accepts the payload and returns it with the next version.
class FakeSyncApi implements SyncApi {
  final List<OutboxEntry> pushed = [];
  final List<DateTime?> pulls = [];
  Future<Map<String, dynamic>> Function(OutboxEntry entry)? onPush;
  SyncChanges? changesResult;
  AppException? pullError;

  @override
  Future<Map<String, dynamic>> push(OutboxEntry entry) async {
    pushed.add(entry);
    if (onPush != null) return onPush!(entry);
    return accept(entry);
  }

  @override
  Future<Map<String, dynamic>> fetch(String entity, String id) async => throw UnimplementedError();

  @override
  Future<List<Map<String, dynamic>>> reviewsOf(String mistakeId) async => throw UnimplementedError();

  @override
  Future<SyncChanges> changes(DateTime? since) async {
    pulls.add(since);
    if (pullError != null) throw pullError!;
    return changesResult ?? SyncChanges(serverTime: DateTime.utc(2026, 12, 1), fullSync: since == null);
  }
}

Map<String, dynamic> serverCopy(Map<String, dynamic> payload, {int version = 1, bool deleted = false}) {
  final now = DateTime.now().toUtc().toIso8601String();
  return {
    'status': 'active',
    'box': 0,
    'nextReviewAt': now,
    'reviewCount': 0,
    ...payload,
    'version': version,
    'isDeleted': deleted,
    'createdAt': now,
    'updatedAt': now,
  };
}

Map<String, dynamic> accept(OutboxEntry entry) =>
    serverCopy(entry.payload ?? {'id': entry.entityId}, version: (entry.baseVersion ?? 0) + 1);

AppException conflictWith(Map<String, dynamic> server) =>
    AppException(code: 'CONFLICT', message: 'Changed elsewhere', statusCode: 409, details: {'server': server});

void main() {
  late AppDatabase database;
  late ChangeBus bus;
  late SubjectRepository subjects;
  late MistakeRepository mistakes;
  late SyncRepository repo;
  late FakeSyncApi api;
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
    repo = SyncRepository(database: database, bus: bus);
    api = FakeSyncApi();
    service = SyncService(
      repository: repo,
      api: api,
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

  /// Sends everything once, the way one push pass of the sync service does.
  Future<void> pushAll() async {
    OutboxEntry? entry;
    while ((entry = await repo.nextEntry()) != null) {
      final current = entry!;
      try {
        await repo.markSent(current, await api.push(current));
      } on AppException catch (e) {
        if (e.isConflict) {
          await repo.recordConflict(current, e.serverCopy!);
        } else {
          await repo.markFailed(current, e.message);
        }
      }
    }
  }

  MistakeInput input(String subjectId, {String title = 'Forgot the half'}) => MistakeInput(
        subjectId: subjectId,
        title: title,
        question: 'Distance from rest?',
        correctAnswer: '1/2 at^2',
        mistakeType: MistakeType.formula,
      );

  group('Push', () {
    test('a sent create empties the queue and saves the server copy', () async {
      final s = await subjects.createSubject(name: 'Physics', colorHex: '#E91E63');
      await pushAll();

      expect(await queue(), isEmpty);
      final saved = (await subjects.getSubject(s.id))!;
      expect(saved.isDirty, isFalse);
      expect(saved.version, 1);
    });

    test('sends parents before children', () async {
      final s = await subjects.createSubject(name: 'Physics', colorHex: '#E91E63');
      final t = await subjects.createTopic(s.id, 'Kinematics');
      await mistakes.create(input(s.id));
      await pushAll();

      expect(api.pushed.map((e) => e.entity), [OutboxEntity.subject, OutboxEntity.topic, OutboxEntity.mistake]);
      expect(api.pushed[1].entityId, t.id);
    });

    test('an update is sent with its base version and stores the new one', () async {
      final s = await subjects.createSubject(name: 'Physics', colorHex: '#E91E63');
      await pushAll();
      await subjects.updateSubject((await subjects.getSubject(s.id))!, name: 'Physics A/L', colorHex: '#E91E63');
      await pushAll();

      expect(api.pushed.last.operation, OutboxOperation.update);
      expect(api.pushed.last.baseVersion, 1);
      expect((await subjects.getSubject(s.id))!.version, 2);
    });

    test('an edit made while the create is in flight is sent next as an update', () async {
      final s = await subjects.createSubject(name: 'Physics', colorHex: '#E91E63');
      api.onPush = (entry) async {
        api.onPush = null;
        await subjects.updateSubject(s, name: 'Physics A/L', colorHex: '#E91E63');
        return accept(entry);
      };

      final first = (await repo.nextEntry())!;
      await repo.markSent(first, await api.push(first));

      final q = await queue();
      expect(q.single.operation, OutboxOperation.update);
      expect(q.single.baseVersion, 1);
      expect(q.single.payload!['name'], 'Physics A/L');
      final local = (await subjects.getSubject(s.id))!;
      expect(local.name, 'Physics A/L');
      expect(local.isDirty, isTrue);
    });

    test('a record deleted while its create is in flight is deleted on the server too', () async {
      final s = await subjects.createSubject(name: 'Physics', colorHex: '#E91E63');
      api.onPush = (entry) async {
        api.onPush = null;
        await subjects.deleteSubject(s.id);
        return accept(entry);
      };

      final first = (await repo.nextEntry())!;
      await repo.markSent(first, await api.push(first));

      final q = await queue();
      expect(q.single.operation, OutboxOperation.delete);
      expect(q.single.entityId, s.id);
    });

    test('a sent delete removes the local tombstone', () async {
      final s = await subjects.createSubject(name: 'Physics', colorHex: '#E91E63');
      await pushAll();
      await subjects.deleteSubject(s.id);
      await pushAll();

      expect(await queue(), isEmpty);
      expect(await database.db.query(AppDatabase.subjects), isEmpty);
    });

    test('a refused entry is skipped until the record is edited', () async {
      final s = await subjects.createSubject(name: 'Physics', colorHex: '#E91E63');
      api.onPush = (_) async => throw const AppException(code: 'DUPLICATE', message: 'Name taken', statusCode: 409);
      await pushAll();

      expect(await repo.nextEntry(), isNull);
      expect((await repo.getIssues()).single.entry.lastError, 'Name taken');

      await subjects.updateSubject(s, name: 'Physics 2', colorHex: '#E91E63');
      expect(await repo.nextEntry(), isNotNull);
    });
  });

  group('Conflicts', () {
    late String subjectId;

    setUp(() async {
      subjectId = (await subjects.createSubject(name: 'Physics', colorHex: '#E91E63')).id;
      await pushAll();
      await subjects.updateSubject((await subjects.getSubject(subjectId))!, name: 'Mine', colorHex: '#E91E63');
    });

    test('a 409 is stored with both versions and the field differences', () async {
      api.onPush = (e) async => throw conflictWith(serverCopy({'id': subjectId, 'name': 'Theirs', 'colorHex': '#E91E63'}, version: 2));
      await pushAll();

      expect(await queue(), isEmpty);
      final conflict = (await repo.getConflicts()).single;
      expect(conflict.title, 'Mine');
      expect(conflict.diffs.single.label, 'Name');
      expect(conflict.diffs.single.local, 'Mine');
      expect(conflict.diffs.single.server, 'Theirs');
    });

    test('keep mine queues the local version as an update of the server version', () async {
      api.onPush = (e) async => throw conflictWith(serverCopy({'id': subjectId, 'name': 'Theirs', 'colorHex': '#E91E63'}, version: 2));
      await pushAll();
      await repo.keepLocal((await repo.getConflicts()).single);

      final q = await queue();
      expect(q.single.operation, OutboxOperation.update);
      expect(q.single.baseVersion, 2);
      expect(q.single.payload!['name'], 'Mine');
      expect(await repo.conflictCount(), 0);
    });

    test('use server overwrites the local copy', () async {
      api.onPush = (e) async => throw conflictWith(serverCopy({'id': subjectId, 'name': 'Theirs', 'colorHex': '#E91E63'}, version: 2));
      await pushAll();
      await repo.useServer((await repo.getConflicts()).single);

      final local = (await subjects.getSubject(subjectId))!;
      expect(local.name, 'Theirs');
      expect(local.version, 2);
      expect(local.isDirty, isFalse);
      expect(await queue(), isEmpty);
    });

    test('an edit to a record deleted on another device is dropped', () async {
      api.onPush = (e) async => throw conflictWith(
            serverCopy({'id': subjectId, 'name': 'Physics', 'colorHex': '#E91E63'}, version: 2, deleted: true),
          );
      await pushAll();

      expect(await repo.conflictCount(), 0);
      expect(await subjects.getSubject(subjectId), isNull);
    });
  });

  group('Pull', () {
    test('saves new records, removes tombstones and remembers the server time', () async {
      final old = await subjects.createSubject(name: 'Old', colorHex: '#E91E63');
      await pushAll();

      final changes = SyncChanges(
        serverTime: DateTime.utc(2026, 12, 10, 8),
        fullSync: false,
        subjects: [
          serverCopy({'id': '11111111-1111-4111-8111-111111111111', 'name': 'Chemistry', 'colorHex': '#4CAF50'}),
          serverCopy({'id': old.id, 'name': 'Old', 'colorHex': '#E91E63'}, version: 2, deleted: true),
        ],
      );
      expect(await repo.applyChanges(changes), 2);

      expect((await subjects.getSubjects()).map((s) => s.name), ['Chemistry']);
      expect(await repo.lastPulledAt(), DateTime.utc(2026, 12, 10, 8));
    });

    test('does not overwrite a record with changes waiting to be pushed', () async {
      final s = await subjects.createSubject(name: 'Physics', colorHex: '#E91E63');
      await pushAll();
      await subjects.updateSubject((await subjects.getSubject(s.id))!, name: 'Local edit', colorHex: '#E91E63');

      await repo.applyChanges(SyncChanges(
        serverTime: DateTime.utc(2026, 12, 10),
        fullSync: false,
        subjects: [serverCopy({'id': s.id, 'name': 'Server edit', 'colorHex': '#E91E63'}, version: 2)],
      ));

      expect((await subjects.getSubject(s.id))!.name, 'Local edit');
    });

    test('keeps a conflicted record and refreshes its server copy', () async {
      final s = await subjects.createSubject(name: 'Physics', colorHex: '#E91E63');
      await pushAll();
      await subjects.updateSubject((await subjects.getSubject(s.id))!, name: 'Mine', colorHex: '#E91E63');
      api.onPush = (e) async => throw conflictWith(serverCopy({'id': s.id, 'name': 'Theirs', 'colorHex': '#E91E63'}, version: 2));
      await pushAll();

      await repo.applyChanges(SyncChanges(
        serverTime: DateTime.utc(2026, 12, 10),
        fullSync: false,
        subjects: [serverCopy({'id': s.id, 'name': 'Theirs again', 'colorHex': '#E91E63'}, version: 3)],
      ));

      expect((await subjects.getSubject(s.id))!.name, 'Mine');
      final conflict = (await repo.getConflicts()).single;
      expect(conflict.serverVersion, 3);
      expect(conflict.diffs.single.server, 'Theirs again');
    });
  });

  group('SyncService', () {
    test('pushes, then pulls from the last server time', () async {
      await subjects.createSubject(name: 'Physics', colorHex: '#E91E63');
      await service.start();
      await service.sync();

      expect(api.pushed, hasLength(1));
      expect(api.pulls.single, isNull);
      expect(service.status, SyncStatus.idle);
      expect(service.pendingCount, 0);
      expect(service.lastSyncedAt, isNotNull);

      await service.sync();
      expect(api.pulls.last, DateTime.utc(2026, 12, 1));
    });

    test('goes offline on a network error and keeps the queue', () async {
      await subjects.createSubject(name: 'Physics', colorHex: '#E91E63');
      api.onPush = (_) async => throw const AppException.network();
      await service.start();
      await service.sync();

      expect(service.status, SyncStatus.offline);
      expect(service.pendingCount, 1);
      expect(api.pulls, isEmpty);
    });

    test('reports conflicts and refused changes as issues', () async {
      final s = await subjects.createSubject(name: 'Physics', colorHex: '#E91E63');
      await subjects.createSubject(name: 'Maths', colorHex: '#3F51B5');
      api.onPush = (e) async {
        if (e.entityId == s.id) {
          throw const AppException(code: 'DUPLICATE', message: 'Name taken', statusCode: 409);
        }
        return accept(e);
      };
      await service.start();
      await service.sync();

      expect(service.failedCount, 1);
      expect(service.issueCount, 1);
      expect(service.pendingCount, 1);
    });
  });
}
