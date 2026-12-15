import '../../core/utils/json_utils.dart';
import '../local/outbox_dao.dart';

/// Response of GET /sync/changes.
class SyncChanges {
  const SyncChanges({
    required this.serverTime,
    required this.fullSync,
    this.subjects = const [],
    this.topics = const [],
    this.mistakes = const [],
    this.reviews = const [],
  });

  factory SyncChanges.fromJson(Map<String, dynamic> json) {
    List<Map<String, dynamic>> list(String key) =>
        ((json[key] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

    return SyncChanges(
      serverTime: dateFromJson(json['serverTime'])!,
      fullSync: json['fullSync'] as bool? ?? false,
      subjects: list('subjects'),
      topics: list('topics'),
      mistakes: list('mistakes'),
      reviews: list('reviews'),
    );
  }

  final DateTime serverTime;
  final bool fullSync;
  final List<Map<String, dynamic>> subjects;
  final List<Map<String, dynamic>> topics;
  final List<Map<String, dynamic>> mistakes;
  final List<Map<String, dynamic>> reviews;

  /// Records per outbox entity, parents first.
  Map<String, List<Map<String, dynamic>>> get byEntity => {
        OutboxEntity.subject: subjects,
        OutboxEntity.topic: topics,
        OutboxEntity.mistake: mistakes,
        OutboxEntity.review: reviews,
      };
}

/// What one sync run did, for the status text.
class SyncReport {
  const SyncReport({this.sent = 0, this.received = 0, this.conflicts = 0, this.failed = 0, this.droppedEdits = 0});

  final int sent;
  final int received;
  final int conflicts;
  final int failed;

  /// Edits discarded because the record had been deleted on another device.
  final int droppedEdits;
}

class FieldDiff {
  const FieldDiff(this.label, this.local, this.server);

  final String label;
  final String local;
  final String server;
}

/// An edit the server rejected because the record changed on another device.
class SyncConflict {
  const SyncConflict({
    required this.id,
    required this.entity,
    required this.entityId,
    required this.local,
    required this.server,
    required this.createdAt,
    this.title = '',
    this.diffs = const [],
  });

  final int id;
  final String entity;
  final String entityId;
  final Map<String, dynamic> local;
  final Map<String, dynamic> server;
  final DateTime createdAt;
  final String title;
  final List<FieldDiff> diffs;

  int get serverVersion => server['version'] as int? ?? 1;
}

/// A queued write the server refused (e.g. a duplicate name), kept until the
/// user edits the record, retries or discards the change.
class SyncIssue {
  const SyncIssue({required this.entry, required this.title});

  final OutboxEntry entry;
  final String title;
}
