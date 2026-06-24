import 'package:flutter_app/core/utils/pii_redactor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('maskName hides all but first character', () {
    expect(PiiRedactor.maskName('Rajesh Kumar'), 'R***********');
  });

  test('maskPhone keeps last four digits', () {
    expect(PiiRedactor.maskPhone('+91 98765 43210'), '********3210');
  });

  test('redactMap masks nested PII keys', () {
    final redacted = PiiRedactor.redactMap({
      'customerName': 'Jane Doe',
      'customerPhone': '5551234567',
      'vehicle': {'ownerName': 'Jane Doe'},
    });

    expect(redacted['customerName'], 'J*******');
    expect(redacted['customerPhone'], '******4567');
    expect((redacted['vehicle'] as Map)['ownerName'], 'J*******');
  });
}
