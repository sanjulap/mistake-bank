import 'dart:async';

import 'package:flutter/foundation.dart';

/// Shared plumbing for screen ViewModels: stream subscriptions that are
/// cancelled on dispose, and no notifications after the screen has closed.
abstract class BaseViewModel extends ChangeNotifier {
  final List<StreamSubscription<Object?>> _subscriptions = [];
  bool _disposed = false;

  bool get isDisposed => _disposed;

  void watch(Stream<Object?> stream, void Function() onChange) {
    _subscriptions.add(stream.listen((_) => onChange()));
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final s in _subscriptions) {
      s.cancel();
    }
    super.dispose();
  }
}
