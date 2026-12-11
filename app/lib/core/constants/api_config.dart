class ApiConfig {
  ApiConfig._();

  // Set with --dart-define=API_BASE_URL=... or --dart-define-from-file=config/<file>.json.
  // The default points at the host machine from the Android emulator.
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:3000/api/v1',
  );

  static const Duration connectTimeout = Duration(seconds: 8);
  static const Duration receiveTimeout = Duration(seconds: 15);
}
