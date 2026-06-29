import 'package:intl/intl.dart';

final inrCurrencyFormat = NumberFormat.currency(
  locale: 'en_IN',
  symbol: 'Rs.',
  decimalDigits: 0,
);

String formatInr(num value) => inrCurrencyFormat.format(value);
