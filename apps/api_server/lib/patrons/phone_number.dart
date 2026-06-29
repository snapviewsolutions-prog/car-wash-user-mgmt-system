/// Normalizes Indian mobile numbers to 10 digits (last 10 of digit stream).
String normalizePhoneNumber(String raw) {
  final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.length < 10) {
    return digits;
  }
  return digits.substring(digits.length - 10);
}

bool isValidPhoneNumber(String raw) {
  final normalized = normalizePhoneNumber(raw);
  return normalized.length == 10 && RegExp(r'^[6-9]\d{9}$').hasMatch(normalized);
}

String maskPhoneNumber(String phone) {
  final normalized = normalizePhoneNumber(phone);
  if (normalized.length < 4) {
    return '****';
  }
  return '****${normalized.substring(normalized.length - 4)}';
}
