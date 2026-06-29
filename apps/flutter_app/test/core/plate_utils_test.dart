import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/core/utils/plate_utils.dart';

void main() {
  group('plate_utils', () {
    test('formatPlateInput inserts hyphens', () {
      expect(formatPlateInput('ka01ab1234'), 'KA-01-AB-1234');
    });

    test('normalizePlate strips separators', () {
      expect(normalizePlate('KA-01-AB-1234'), 'KA01AB1234');
    });

    test('isCompletePlate accepts formatted Indian plate', () {
      expect(isCompletePlate('KA-01-AB-1234'), isTrue);
    });

    test('looksLikePlateQuery detects formatted and compact plates', () {
      expect(looksLikePlateQuery('KA-01-AB-1234'), isTrue);
      expect(looksLikePlateQuery('KA01AB1234'), isTrue);
      expect(looksLikePlateQuery('KA01'), isTrue);
      expect(looksLikePlateQuery('Rajesh Kumar'), isFalse);
    });

    test('looksLikePhoneQuery detects digit-only phone input', () {
      expect(looksLikePhoneQuery('9876543210'), isTrue);
      expect(looksLikePhoneQuery('+91 9876543210'), isTrue);
      expect(looksLikePhoneQuery('KA-01-AB-1234'), isFalse);
      expect(looksLikePhoneQuery('Rajesh Kumar'), isFalse);
    });
  });
}
