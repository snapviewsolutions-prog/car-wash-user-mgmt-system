/// Strips non-alphanumeric characters and uppercases for API lookup.
String normalizePlate(String raw) => raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

/// Formats a plate as XX-00-XX-0000 while the user types.
String formatPlateInput(String raw) {
  var value = raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  if (value.length > 2) value = '${value.substring(0, 2)}-${value.substring(2)}';
  if (value.length > 5) value = '${value.substring(0, 5)}-${value.substring(5)}';
  if (value.length > 8) value = '${value.substring(0, 8)}-${value.substring(8)}';
  if (value.length > 13) value = value.substring(0, 13);
  return value;
}

bool isCompletePlate(String plate) {
  return RegExp(r'^[A-Z]{2}-[0-9]{2}-[A-Z]{1,2}-[0-9]{1,4}$').hasMatch(plate) ||
      normalizePlate(plate).length >= 6;
}

/// Formats a normalized plate for display (e.g. KL11BB8123 → KL-11-BB-8123).
String formatPlateDisplay(String raw) {
  if (raw.contains('-')) {
    return raw.toUpperCase();
  }
  return formatPlateInput(raw);
}
