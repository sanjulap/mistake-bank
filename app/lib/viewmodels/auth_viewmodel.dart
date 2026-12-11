import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../data/models/user.dart';
import '../data/repositories/auth_repository.dart';

enum AuthStatus { unknown, authenticated, unauthenticated }

class AuthViewModel extends ChangeNotifier {
  AuthViewModel(this._repository) {
    _repository.onSessionExpired = _handleSessionExpired;
  }

  final AuthRepository _repository;

  AuthStatus _status = AuthStatus.unknown;
  User? _user;
  bool _isBusy = false;
  String? _errorMessage;
  Map<String, String> _fieldErrors = const {};

  AuthStatus get status => _status;
  User? get user => _user;
  bool get isBusy => _isBusy;
  String? get errorMessage => _errorMessage;

  String? fieldError(String field) => _fieldErrors[field];

  Future<void> init() async {
    _user = await _repository.restoreSession();
    _status = _user == null ? AuthStatus.unauthenticated : AuthStatus.authenticated;
    notifyListeners();
    if (_user != null) _refreshProfile();
  }

  Future<bool> login(String email, String password) =>
      _authenticate(() => _repository.login(email, password));

  Future<bool> register(String name, String email, String password) =>
      _authenticate(() => _repository.register(name, email, password));

  Future<void> logout() async {
    await _repository.logout();
    _user = null;
    _status = AuthStatus.unauthenticated;
    notifyListeners();
  }

  void clearErrors() {
    if (_errorMessage == null && _fieldErrors.isEmpty) return;
    _errorMessage = null;
    _fieldErrors = const {};
    notifyListeners();
  }

  Future<bool> _authenticate(Future<User> Function() action) async {
    _isBusy = true;
    _errorMessage = null;
    _fieldErrors = const {};
    notifyListeners();

    try {
      _user = await action();
      _status = AuthStatus.authenticated;
      return true;
    } on AppException catch (e) {
      _applyError(e);
      return false;
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  void _applyError(AppException e) {
    final fields = {for (final f in e.fieldErrors) f.field: f.message};
    // The API reports an already registered email as a general conflict.
    if (e.statusCode == 409) fields['email'] = e.message;
    _fieldErrors = fields;
    _errorMessage = fields.isEmpty ? e.message : null;
  }

  Future<void> _refreshProfile() async {
    try {
      _user = await _repository.refreshProfile();
      notifyListeners();
    } on AppException catch (e) {
      // Offline start keeps the saved session; a rejected token is handled by _handleSessionExpired.
      if (!e.isNetwork && !e.isUnauthorized) debugPrint('Profile refresh failed: $e');
    }
  }

  Future<void> _handleSessionExpired() async {
    if (_status != AuthStatus.authenticated) return;
    await _repository.expireSession();
    _status = AuthStatus.unauthenticated;
    _errorMessage = 'Your session has expired. Please log in again.';
    notifyListeners();
  }
}
