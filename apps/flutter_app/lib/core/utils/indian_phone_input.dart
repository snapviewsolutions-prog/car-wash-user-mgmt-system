import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'plate_utils.dart';

const kIndianPhonePrefix = '+91 ';

TextStyle indianPhonePrefixStyle(BuildContext context) {
  final theme = Theme.of(context);
  return (theme.textTheme.titleMedium ?? const TextStyle()).copyWith(
    color: theme.colorScheme.onSurface,
    fontWeight: FontWeight.w600,
  );
}

InputDecoration indianPhoneDecoration({
  required BuildContext context,
  required String labelText,
  String? hintText,
  Widget? suffixIcon,
  Widget? prefixIcon,
}) {
  return InputDecoration(
    labelText: labelText,
    hintText: hintText ?? '9876543210',
    prefixText: kIndianPhonePrefix,
    prefixStyle: indianPhonePrefixStyle(context),
    prefixIcon: prefixIcon,
    border: const OutlineInputBorder(),
    suffixIcon: suffixIcon,
  );
}

List<TextInputFormatter> get indianPhoneInputFormatters => [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(10),
    ];

/// Keeps the controller to at most 10 digits (prefix is shown via [prefixText]).
void syncPhoneDigitsController(TextEditingController controller, String raw) {
  final digits = normalizePhoneDigits(raw);
  final limited = digits.length > 10 ? digits.substring(0, 10) : digits;
  if (limited != controller.text) {
    controller.value = TextEditingValue(
      text: limited,
      selection: TextSelection.collapsed(offset: limited.length),
    );
  }
}

String? phoneDigitsForApi(String raw) {
  final digits = normalizePhoneDigits(raw.trim());
  if (digits.isEmpty) {
    return null;
  }
  if (!isCompletePhone(digits)) {
    return null;
  }
  return digits;
}

String formatPhoneDisplay(String? raw) {
  if (raw == null || raw.isEmpty) {
    return '';
  }
  final digits = normalizePhoneDigits(raw);
  if (digits.isEmpty) {
    return '';
  }
  return '$kIndianPhonePrefix$digits';
}
