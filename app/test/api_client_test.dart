import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mistake_bank/core/errors/app_exception.dart';
import 'package:mistake_bank/core/network/api_client.dart';
import 'package:mistake_bank/data/models/user.dart';
import 'package:mistake_bank/services/token_storage.dart';

/// Returns a fixed response and records the last request.
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.status, this.body, {this.error});

  final int status;
  final Object? body;
  final DioExceptionType? error;
  RequestOptions? lastRequest;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    lastRequest = options;
    if (error != null) throw DioException(requestOptions: options, type: error!);
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

Future<AppException> failureOf(Future<dynamic> request) async {
  try {
    await request;
  } on AppException catch (e) {
    return e;
  }
  throw TestFailure('Expected an AppException');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late TokenStorage storage;

  ApiClient clientWith(FakeAdapter adapter) {
    final dio = Dio(BaseOptions(baseUrl: 'http://test/api/v1'))..httpClientAdapter = adapter;
    return ApiClient(tokenStorage: storage, dio: dio);
  }

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    storage = TokenStorage();
  });

  test('returns the decoded body on success', () async {
    final client = clientWith(FakeAdapter(200, {'data': {'ok': true}}));
    final body = await client.get('/health');
    expect(body['data']['ok'], isTrue);
  });

  test('attaches the saved token', () async {
    await storage.save('abc', const User(id: '1', name: 'A', email: 'a@b.c'));
    final adapter = FakeAdapter(200, {});
    await clientWith(adapter).get('/auth/me');
    expect(adapter.lastRequest!.headers['Authorization'], 'Bearer abc');
  });

  test('maps validation errors with field details', () async {
    final client = clientWith(FakeAdapter(400, {
      'error': {
        'code': 'VALIDATION_ERROR',
        'message': 'Invalid data',
        'details': [
          {'field': 'email', 'message': 'Email is not valid'},
        ],
      },
    }));
    final error = await failureOf(client.post('/auth/register'));
    expect(error.statusCode, 400);
    expect(error.fieldErrors.single.field, 'email');
  });

  test('exposes the server copy on a version conflict', () async {
    final client = clientWith(FakeAdapter(409, {
      'error': {
        'code': 'CONFLICT',
        'message': 'Changed on another device',
        'details': {
          'server': {'id': 's1', 'version': 3},
        },
      },
    }));
    final error = await failureOf(client.put('/subjects/s1'));
    expect(error.isConflict, isTrue);
    expect(error.serverCopy!['version'], 3);
  });

  test('maps connection failures to a network error', () async {
    final client = clientWith(FakeAdapter(0, null, error: DioExceptionType.connectionError));
    final error = await failureOf(client.get('/subjects'));
    expect(error.isNetwork, isTrue);
  });

  test('reports 401 only for requests that carried a token', () async {
    var calls = 0;
    final body = {
      'error': {'code': 'UNAUTHORIZED', 'message': 'Invalid email or password'},
    };

    final anonymous = clientWith(FakeAdapter(401, body))..onUnauthorized = () => calls++;
    await expectLater(anonymous.post('/auth/login'), throwsA(isA<AppException>()));
    expect(calls, 0);

    await storage.save('expired', const User(id: '1', name: 'A', email: 'a@b.c'));
    final signedIn = clientWith(FakeAdapter(401, body))..onUnauthorized = () => calls++;
    await expectLater(signedIn.get('/subjects'), throwsA(isA<AppException>()));
    expect(calls, 1);
  });
}
