import 'package:flutter/foundation.dart';

import '../../core/network/api_client.dart';
import '../../services/token_storage.dart';
import '../local/app_database.dart';
import '../models/user.dart';
import '../remote/auth_api.dart';

class AuthRepository {
  AuthRepository({
    required this._api,
    required this._client,
    required this._tokenStorage,
    required this._database,
  });

  final AuthApi _api;
  final ApiClient _client;
  final TokenStorage _tokenStorage;
  final AppDatabase _database;

  set onSessionExpired(VoidCallback? callback) => _client.onUnauthorized = callback;

  /// Returns the saved user if a token exists. Works offline.
  Future<User?> restoreSession() async {
    final token = await _tokenStorage.readToken();
    if (token == null) return null;
    return _tokenStorage.readUser();
  }

  Future<User> login(String email, String password) async {
    final result = await _api.login(email: email.trim(), password: password);
    await _startSession(result);
    return result.user;
  }

  Future<User> register(String name, String email, String password) async {
    final result = await _api.register(name: name.trim(), email: email.trim(), password: password);
    await _startSession(result);
    return result.user;
  }

  /// Confirms the token with the server and refreshes the saved profile.
  Future<User> refreshProfile() async {
    final user = await _api.me();
    await _tokenStorage.saveUser(user);
    return user;
  }

  /// Sends a health request without waiting for it, so a sleeping server starts
  /// while the user is still typing on the login screen.
  void wakeServer() {
    _api.ping().catchError((Object _) {});
  }

  Future<void> logout() async {
    await _tokenStorage.clear();
    await _database.clearAll();
  }

  Future<void> expireSession() => _tokenStorage.clearToken();

  Future<void> _startSession(AuthResult result) async {
    // Local data belongs to whoever was signed in before, so start from an empty store.
    final previous = await _tokenStorage.readUser();
    if (previous == null || previous.id != result.user.id) {
      await _database.clearAll();
    }
    await _tokenStorage.save(result.token, result.user);
  }
}
