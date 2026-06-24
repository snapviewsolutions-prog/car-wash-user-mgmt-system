import 'package:test/test.dart';

import 'package:api_server/vehicles/registration_number.dart';

void main() {
  group('normalizeRegistrationNumber', () {
    test('strips hyphens and uppercases', () {
      expect(normalizeRegistrationNumber('ka-01-ab-1234'), 'KA01AB1234');
    });

    test('handles plain alphanumeric input', () {
      expect(normalizeRegistrationNumber('  ka01ab1234 '), 'KA01AB1234');
    });
  });
}
