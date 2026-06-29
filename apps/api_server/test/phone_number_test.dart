import 'package:test/test.dart';

import 'package:api_server/patrons/phone_number.dart';

void main() {
  group('phone_number', () {
    test('normalizes to last 10 digits', () {
      expect(normalizePhoneNumber('+91 98765 43210'), '9876543210');
      expect(normalizePhoneNumber('09876543210'), '9876543210');
    });

    test('validates Indian mobile numbers', () {
      expect(isValidPhoneNumber('9876543210'), isTrue);
      expect(isValidPhoneNumber('5876543210'), isFalse);
      expect(isValidPhoneNumber('12345'), isFalse);
    });

    test('masks phone for supervisor view', () {
      expect(maskPhoneNumber('9876543210'), '****3210');
    });
  });
}
