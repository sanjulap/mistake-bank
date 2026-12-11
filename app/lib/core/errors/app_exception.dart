class FieldError {
  const FieldError(this.field, this.message);

  final String field;
  final String message;
}

/// Every failure from the API or the network is converted to this type,
/// so the UI only has to deal with one kind of error.
class AppException implements Exception {
  const AppException({
    required this.code,
    required this.message,
    this.statusCode,
    this.details,
  });

  const AppException.network([String message = 'Cannot reach the server. Check your connection.'])
      : this(code: networkError, message: message);

  static const String networkError = 'NETWORK_ERROR';
  static const String timeout = 'TIMEOUT';

  final String code;
  final String message;
  final int? statusCode;

  /// A list of {field, message} for validation errors, or {server: {...}} for conflicts.
  final Object? details;

  bool get isNetwork => code == networkError || code == timeout;
  bool get isUnauthorized => statusCode == 401;
  bool get isConflict => code == 'CONFLICT' && serverCopy != null;
  bool get isDuplicate => code == 'DUPLICATE';

  List<FieldError> get fieldErrors {
    final d = details;
    if (d is! List) return const [];
    return [
      for (final item in d)
        if (item is Map && item['field'] != null)
          FieldError(item['field'].toString(), item['message']?.toString() ?? 'Invalid value'),
    ];
  }

  Map<String, dynamic>? get serverCopy {
    final d = details;
    if (d is Map && d['server'] is Map) return Map<String, dynamic>.from(d['server'] as Map);
    return null;
  }

  @override
  String toString() => 'AppException($code, $statusCode): $message';
}
