class ApiConfig {
  ApiConfig._();

  // Set with --dart-define=API_BASE_URL=... or --dart-define-from-file=config/<file>.json.
  // The default points at the host machine from the Android emulator.
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:3000/api/v1',
  );

  // The hosted API sleeps when idle and can take up to a minute to answer the first request.
  static const Duration connectTimeout = Duration(seconds: 20);
  static const Duration receiveTimeout = Duration(seconds: 70);

  /// How long a login or register waits before the UI says the server is waking up.
  static const Duration slowRequestHint = Duration(seconds: 5);
}
