/// Normalizes licence plates for storage and lookup (alphanumeric, uppercase).
String normalizeRegistrationNumber(String raw) {
  return raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
}
