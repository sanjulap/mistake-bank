// Mirrors the API's validation rules so most errors are caught before a request.
class Validators {
  Validators._();

  static final RegExp _email = RegExp(r'^\S+@\S+\.\S+$');
  static final RegExp _digit = RegExp(r'\d');

  static String? required(String? value, [String label = 'This field']) {
    if (value == null || value.trim().isEmpty) return '$label is required';
    return null;
  }

  static String? name(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Name is required';
    if (v.length < 2) return 'Name must be at least 2 characters';
    if (v.length > 60) return 'Name must be at most 60 characters';
    return null;
  }

  static String? email(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Email is required';
    if (!_email.hasMatch(v)) return 'Enter a valid email address';
    return null;
  }

  static String? loginPassword(String? value) {
    if (value == null || value.isEmpty) return 'Password is required';
    return null;
  }

  static String? newPassword(String? value) {
    final v = value ?? '';
    if (v.length < 8) return 'Password must be at least 8 characters';
    if (!_digit.hasMatch(v)) return 'Password must contain a number';
    return null;
  }

  static String? Function(String?) confirmPassword(String Function() original) {
    return (value) => value == original() ? null : 'Passwords do not match';
  }

  static String? length(String? value, {required String label, int min = 0, required int max}) {
    final v = value?.trim() ?? '';
    if (min > 0 && v.isEmpty) return '$label is required';
    if (v.length < min) return '$label must be at least $min characters';
    if (v.length > max) return '$label must be at most $max characters';
    return null;
  }
}
