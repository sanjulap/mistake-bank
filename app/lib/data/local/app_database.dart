import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Local SQLite store. The app reads and writes here first; the sync service
/// pushes the outbox to the API and pulls server changes back in.
class AppDatabase {
  AppDatabase._(this.db);

  static const String fileName = 'mistake_bank.db';
  static const int schemaVersion = 1;

  static const String subjects = 'subjects';
  static const String topics = 'topics';
  static const String mistakes = 'mistakes';
  static const String reviews = 'reviews';
  static const String outbox = 'outbox';
  static const String conflicts = 'conflicts';
  static const String syncMeta = 'sync_meta';

  final Database db;

  static Future<AppDatabase> open({String? path, DatabaseFactory? factory}) async {
    final dbFactory = factory ?? databaseFactory;
    final dbPath = path ?? p.join(await dbFactory.getDatabasesPath(), fileName);
    final db = await dbFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(version: schemaVersion, onCreate: _onCreate),
    );
    return AppDatabase._(db);
  }

  static Future<void> _onCreate(Database db, int version) async {
    final batch = db.batch();

    batch.execute('''
      CREATE TABLE $subjects (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        colorHex TEXT NOT NULL,
        examDate INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        isDeleted INTEGER NOT NULL DEFAULT 0,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL,
        isDirty INTEGER NOT NULL DEFAULT 0
      )''');

    batch.execute('''
      CREATE TABLE $topics (
        id TEXT PRIMARY KEY,
        subjectId TEXT NOT NULL,
        name TEXT NOT NULL,
        version INTEGER NOT NULL DEFAULT 1,
        isDeleted INTEGER NOT NULL DEFAULT 0,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL,
        isDirty INTEGER NOT NULL DEFAULT 0
      )''');
    batch.execute('CREATE INDEX idx_topics_subject ON $topics (subjectId)');

    batch.execute('''
      CREATE TABLE $mistakes (
        id TEXT PRIMARY KEY,
        subjectId TEXT NOT NULL,
        topicId TEXT,
        title TEXT NOT NULL,
        question TEXT NOT NULL,
        myAnswer TEXT NOT NULL DEFAULT '',
        correctAnswer TEXT NOT NULL,
        mistakeType TEXT NOT NULL,
        source TEXT NOT NULL DEFAULT '',
        severity INTEGER NOT NULL DEFAULT 2,
        fixNote TEXT NOT NULL DEFAULT '',
        status TEXT NOT NULL DEFAULT 'active',
        box INTEGER NOT NULL DEFAULT 0,
        nextReviewAt INTEGER NOT NULL,
        lastReviewedAt INTEGER,
        reviewCount INTEGER NOT NULL DEFAULT 0,
        version INTEGER NOT NULL DEFAULT 1,
        isDeleted INTEGER NOT NULL DEFAULT 0,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL,
        isDirty INTEGER NOT NULL DEFAULT 0
      )''');
    batch.execute('CREATE INDEX idx_mistakes_subject ON $mistakes (subjectId)');
    batch.execute('CREATE INDEX idx_mistakes_due ON $mistakes (status, nextReviewAt)');

    batch.execute('''
      CREATE TABLE $reviews (
        id TEXT PRIMARY KEY,
        mistakeId TEXT NOT NULL,
        result TEXT NOT NULL,
        reviewedAt INTEGER NOT NULL,
        boxBefore INTEGER NOT NULL,
        boxAfter INTEGER NOT NULL,
        statusBefore TEXT NOT NULL,
        statusAfter TEXT NOT NULL,
        nextReviewAtBefore INTEGER,
        lastReviewedAtBefore INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        isDeleted INTEGER NOT NULL DEFAULT 0,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL,
        isDirty INTEGER NOT NULL DEFAULT 0
      )''');
    batch.execute('CREATE INDEX idx_reviews_mistake ON $reviews (mistakeId)');
    batch.execute('CREATE INDEX idx_reviews_date ON $reviews (reviewedAt)');

    // Pending writes, replayed against the API in seq order.
    batch.execute('''
      CREATE TABLE $outbox (
        seq INTEGER PRIMARY KEY AUTOINCREMENT,
        entity TEXT NOT NULL,
        entityId TEXT NOT NULL,
        operation TEXT NOT NULL,
        payload TEXT,
        baseVersion INTEGER,
        createdAt INTEGER NOT NULL,
        attempts INTEGER NOT NULL DEFAULT 0,
        lastError TEXT
      )''');
    batch.execute('CREATE INDEX idx_outbox_entity ON $outbox (entity, entityId)');

    // Edits the server rejected with 409, kept until the user picks a version.
    batch.execute('''
      CREATE TABLE $conflicts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        entity TEXT NOT NULL,
        entityId TEXT NOT NULL,
        localData TEXT NOT NULL,
        serverData TEXT NOT NULL,
        createdAt INTEGER NOT NULL
      )''');

    batch.execute('CREATE TABLE $syncMeta (key TEXT PRIMARY KEY, value TEXT)');

    await batch.commit(noResult: true);
  }

  Future<String?> getMeta(String key) async {
    final rows = await db.query(syncMeta, where: 'key = ?', whereArgs: [key], limit: 1);
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  Future<void> setMeta(String key, String? value) =>
      db.insert(syncMeta, {'key': key, 'value': value}, conflictAlgorithm: ConflictAlgorithm.replace);

  /// Removes all local data, used on logout so the next user starts clean.
  Future<void> clearAll() async {
    final batch = db.batch();
    for (final table in [subjects, topics, mistakes, reviews, outbox, conflicts, syncMeta]) {
      batch.delete(table);
    }
    await batch.commit(noResult: true);
  }

  Future<void> close() => db.close();
}
