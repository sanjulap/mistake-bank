import '../../core/network/api_client.dart';
import '../models/user.dart';

class AuthResult {
  const AuthResult(this.token, this.user);

  final String token;
  final User user;
}

class AuthApi {
  AuthApi(this._client);

  final ApiClient _client;

  Future<AuthResult> register({required String name, required String email, required String password}) async {
    final body = await _client.post('/auth/register', body: {'name': name, 'email': email, 'password': password});
    return _toResult(body);
  }

  Future<AuthResult> login({required String email, required String password}) async {
    final body = await _client.post('/auth/login', body: {'email': email, 'password': password});
    return _toResult(body);
  }

  Future<User> me() async {
    final body = await _client.get('/auth/me') as Map<String, dynamic>;
    return User.fromJson(body['user'] as Map<String, dynamic>);
  }

  /// A cheap request that starts the server if it is asleep.
  Future<void> ping() => _client.get('/health');

  AuthResult _toResult(dynamic body) {
    final map = body as Map<String, dynamic>;
    return AuthResult(map['token'] as String, User.fromJson(map['user'] as Map<String, dynamic>));
  }
}
