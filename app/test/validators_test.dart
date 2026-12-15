import 'package:flutter_test/flutter_test.dart';
import 'package:mistake_bank/core/utils/validators.dart';

void main() {
  test('email', () {
    expect(Validators.email(''), 'Email is required');
    expect(Validators.email('bad'), isNotNull);
    expect(Validators.email(' student@example.com '), isNull);
  });

  test('new password matches the API rules', () {
    expect(Validators.newPassword('short1'), 'Password must be at least 8 characters');
    expect(Validators.newPassword('longenough'), 'Password must contain a number');
    expect(Validators.newPassword('secret123'), isNull);
  });

  test('name length', () {
    expect(Validators.name(' A '), isNotNull);
    expect(Validators.name('Al'), isNull);
    expect(Validators.name('x' * 61), isNotNull);
  });

  test('confirm password compares with the current value', () {
    var original = 'secret123';
    final validate = Validators.confirmPassword(() => original);
    expect(validate('secret123'), isNull);
    original = 'changed1';
    expect(validate('secret123'), 'Passwords do not match');
  });
}
