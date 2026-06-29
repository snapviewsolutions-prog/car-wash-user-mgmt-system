import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/presentation/widgets/job_payment_logic.dart';

void main() {
  group('validatePaymentInput', () {
    test('accepts cash payment with valid amount', () {
      final result = validatePaymentInput(
        mode: PaymentSheetMode.cash,
        amountText: '500',
        cashText: '',
        upiText: '',
      );
      expect(result.isSuccess, isTrue);
      expect(result.amountPaid, 500);
      expect(result.paymentMethod, 'Cash');
    });

    test('rejects empty amount', () {
      final result = validatePaymentInput(
        mode: PaymentSheetMode.cash,
        amountText: '',
        cashText: '',
        upiText: '',
      );
      expect(result.isSuccess, isFalse);
      expect(result.error, contains('valid amount'));
    });

    test('requires split amounts to add up to total', () {
      final mismatch = validatePaymentInput(
        mode: PaymentSheetMode.split,
        amountText: '500',
        cashText: '200',
        upiText: '200',
      );
      expect(mismatch.isSuccess, isFalse);

      final valid = validatePaymentInput(
        mode: PaymentSheetMode.split,
        amountText: '500',
        cashText: '250',
        upiText: '250',
      );
      expect(valid.isSuccess, isTrue);
      expect(valid.cashAmount, 250);
      expect(valid.upiAmount, 250);
      expect(valid.paymentMethod, 'UPI+Cash');
    });

    test('jobHasFixedPrice is true only for positive price', () {
      expect(jobHasFixedPrice(500), isTrue);
      expect(jobHasFixedPrice(0), isFalse);
      expect(jobHasFixedPrice(null), isFalse);
    });
  });
}
