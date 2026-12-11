import 'dart:async';

/// Broadcasts the name of a table whenever its local data changes, so open
/// screens can reload after a save, a delete or a sync.
class ChangeBus {
  final _controller = StreamController<String>.broadcast();

  Stream<String> get changes => _controller.stream;

  void notify(String table) => _controller.add(table);

  void dispose() => _controller.close();
}
