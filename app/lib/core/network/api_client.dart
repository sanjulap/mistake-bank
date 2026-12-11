import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../services/token_storage.dart';
import '../constants/api_config.dart';
import '../errors/app_exception.dart';

class ApiClient {
  ApiClient({required this._tokenStorage, String? baseUrl, Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              baseUrl: baseUrl ?? ApiConfig.baseUrl,
              connectTimeout: ApiConfig.connectTimeout,
              receiveTimeout: ApiConfig.receiveTimeout,
              contentType: Headers.jsonContentType,
              responseType: ResponseType.json,
            )) {
    _dio.interceptors.add(InterceptorsWrapper(onRequest: _attachToken));
  }

  final Dio _dio;
  final TokenStorage _tokenStorage;

  /// Called when an authenticated request gets a 401 (expired or revoked token).
  VoidCallback? onUnauthorized;

  String get baseUrl => _dio.options.baseUrl;

  Future<void> _attachToken(RequestOptions options, RequestInterceptorHandler handler) async {
    final token = await _tokenStorage.readToken();
    if (token != null) options.headers['Authorization'] = 'Bearer $token';
    handler.next(options);
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) =>
      _send(() => _dio.get(path, queryParameters: query));

  Future<dynamic> post(String path, {Object? body}) => _send(() => _dio.post(path, data: body));

  Future<dynamic> put(String path, {Object? body}) => _send(() => _dio.put(path, data: body));

  Future<dynamic> delete(String path, {Map<String, dynamic>? query}) =>
      _send(() => _dio.delete(path, queryParameters: query));

  Future<dynamic> _send(Future<Response<dynamic>> Function() request) async {
    try {
      final response = await request();
      return response.data;
    } on DioException catch (e) {
      final error = _toAppException(e);
      if (error.isUnauthorized && e.requestOptions.headers.containsKey('Authorization')) {
        onUnauthorized?.call();
      }
      throw error;
    }
  }

  AppException _toAppException(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return const AppException(code: AppException.timeout, message: 'The server took too long to respond.');
      case DioExceptionType.connectionError:
        return const AppException.network();
      case DioExceptionType.badResponse:
        return _fromResponse(e.response!);
      case DioExceptionType.cancel:
        return const AppException(code: 'CANCELLED', message: 'Request was cancelled.');
      case DioExceptionType.badCertificate:
      case DioExceptionType.unknown:
        return const AppException.network();
    }
  }

  AppException _fromResponse(Response<dynamic> response) {
    final body = response.data;
    final error = body is Map ? body['error'] : null;
    if (error is Map) {
      return AppException(
        code: error['code']?.toString() ?? 'ERROR',
        message: error['message']?.toString() ?? 'Something went wrong.',
        statusCode: response.statusCode,
        details: error['details'],
      );
    }
    return AppException(
      code: 'HTTP_${response.statusCode}',
      message: 'Unexpected server response (${response.statusCode}).',
      statusCode: response.statusCode,
    );
  }
}
