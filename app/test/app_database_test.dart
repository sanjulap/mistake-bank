import 'package:flutter_test/flutter_test.dart';
import 'package:mistake_bank/data/local/app_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late AppDatabase database;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    database = await AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfi);
  });

  tearDown(() => database.close());

  test('creates all tables', () async {
    final rows = await database.db.query('sqlite_master', columns: ['name'], where: "type = 'table'");
    final names = rows.map((r) => r['name']).toSet();
    expect(
      names,
      containsAll(['subjects', 'topics', 'mistakes', 'reviews', 'outbox', 'conflicts', 'sync_meta']),
    );
  });

  test('stores and replaces sync metadata', () async {
    expect(await database.getMeta('lastPulledAt'), isNull);
    await database.setMeta('lastPulledAt', '2026-12-11T08:00:00.000Z');
    await database.setMeta('lastPulledAt', '2026-12-11T09:00:00.000Z');
    expect(await database.getMeta('lastPulledAt'), '2026-12-11T09:00:00.000Z');
  });

  test('outbox keeps insertion order', () async {
    for (final op in ['create', 'update', 'delete']) {
      await database.db.insert('outbox', {
        'entity': 'subject',
        'entityId': 's1',
        'operation': op,
        'createdAt': DateTime.now().millisecondsSinceEpoch,
      });
    }
    final rows = await database.db.query('outbox', orderBy: 'seq');
    expect(rows.map((r) => r['operation']), ['create', 'update', 'delete']);
  });

  test('clearAll empties every table', () async {
    await database.setMeta('k', 'v');
    await database.db.insert('subjects', {
      'id': 's1',
      'name': 'Physics',
      'colorHex': '#3F51B5',
      'createdAt': 0,
      'updatedAt': 0,
    });
    await database.clearAll();
    expect(await database.db.query('subjects'), isEmpty);
    expect(await database.getMeta('k'), isNull);
  });
}
