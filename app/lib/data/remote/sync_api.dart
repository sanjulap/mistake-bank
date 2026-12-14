import '../../core/network/api_client.dart';
import '../local/outbox_dao.dart';
import '../models/sync_models.dart';

/// HTTP side of sync: replays outbox entries through the normal CRUD
/// endpoints (push) and downloads changes since the last pull.
class SyncApi {
  SyncApi(this._client);

  final ApiClient _client;

  static const Map<String, String> _paths = {
    OutboxEntity.subject: '/subjects',
    OutboxEntity.topic: '/topics',
    OutboxEntity.mistake: '/mistakes',
  };

  static bool canPush(String entity) => _paths.containsKey(entity);

  /// Sends one outbox entry and returns the server's copy of the record.
  Future<Map<String, dynamic>> push(OutboxEntry entry) async {
    final base = _paths[entry.entity];
    if (base == null) throw UnsupportedError('Cannot push ${entry.entity}');

    final dynamic body = switch (entry.operation) {
      OutboxOperation.create => await _client.post(base, body: entry.payload),
      OutboxOperation.update => await _client.put(
          '$base/${entry.entityId}',
          body: {...?entry.payload, 'version': entry.baseVersion},
        ),
      OutboxOperation.delete => await _client.delete('$base/${entry.entityId}'),
      _ => throw UnsupportedError('Unknown operation ${entry.operation}'),
    };
    return _data(body);
  }

  Future<Map<String, dynamic>> fetch(String entity, String id) async {
    final base = _paths[entity];
    if (base == null) throw UnsupportedError('Cannot fetch $entity');
    return _data(await _client.get('$base/$id'));
  }

  Future<SyncChanges> changes(DateTime? since) async {
    final body = await _client.get(
      '/sync/changes',
      query: since == null ? null : {'since': since.toUtc().toIso8601String()},
    );
    return SyncChanges.fromJson(_data(body));
  }

  Map<String, dynamic> _data(dynamic body) => Map<String, dynamic>.from((body as Map)['data'] as Map);
}
