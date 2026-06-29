import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/core/utils/indian_phone_input.dart';
import 'package:flutter_app/core/utils/plate_utils.dart';

void main() {
  group('indian_phone_input', () {
    test('formatPhoneDisplay adds +91 prefix', () {
      expect(formatPhoneDisplay('9876543210'), '+91 9876543210');
      expect(formatPhoneDisplay('+91 9876543210'), '+91 9876543210');
    });

    test('phoneDigitsForApi returns 10 digits when valid', () {
      expect(phoneDigitsForApi('+91 9876543210'), '9876543210');
      expect(phoneDigitsForApi('98765'), isNull);
      expect(phoneDigitsForApi(''), isNull);
    });

    test('normalizePhoneDigits strips country code', () {
      expect(normalizePhoneDigits('+91 9876543210'), '9876543210');
      expect(normalizePhoneDigits('919876543210'), '9876543210');
    });
  });
}
