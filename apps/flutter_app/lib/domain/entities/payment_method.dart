class PaymentMethod {
  const PaymentMethod._();

  static const cash = 'Cash';
  static const upi = 'UPI';
  static const upiCash = 'UPI+Cash';

  static const values = [cash, upi, upiCash];

  static bool isValid(String? value) =>
      value != null && values.contains(value);
}
