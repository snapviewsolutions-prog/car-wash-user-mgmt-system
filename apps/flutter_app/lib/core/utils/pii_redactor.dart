import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Masks or hashes customer PII for logs and debug output only.
///
/// API payloads still carry real values — business operations require them.
/// Server-side pseudonymization remains the source of truth per the
/// implementation plan.
abstract final class PiiRedactor {
  static String maskName(String? name) {
    if (name == null || name.isEmpty) {
      return '[redacted]';
    }
    final trimmed = name.trim();
    if (trimmed.length <= 1) {
      return '*';
    }
    return '${trimmed[0]}${'*' * (trimmed.length - 1)}';
  }

  static String maskPhone(String? phone) {
    if (phone == null || phone.isEmpty) {
      return '[redacted]';
    }
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.length <= 4) {
      return '*' * digits.length;
    }
    return '${'*' * (digits.length - 4)}${digits.substring(digits.length - 4)}';
  }

  static String pseudonymize(String? value, {String salt = 'carwash-pii'}) {
    if (value == null || value.isEmpty) {
      return '';
    }
    final digest = sha256.convert(utf8.encode('$salt:${value.trim().toLowerCase()}'));
    return digest.toString().substring(0, 12);
  }

  /// Redacts known PII keys inside a JSON-like map for safe logging.
  static Map<String, dynamic> redactMap(Map<String, dynamic> data) {
    const piiKeys = {
      'customerName',
      'customerPhone',
      'ownerName',
      'ownerPhone',
      'name',
      'phone',
      'email',
    };

    return data.map((key, value) {
      if (!piiKeys.contains(key)) {
        return MapEntry(key, value is Map<String, dynamic> ? redactMap(value) : value);
      }
      if (value is! String) {
        return MapEntry(key, '[redacted]');
      }
      if (key.toLowerCase().contains('phone')) {
        return MapEntry(key, maskPhone(value));
      }
      if (key.toLowerCase().contains('email')) {
        return MapEntry(key, '${value.split('@').first[0]}***@${value.split('@').last}');
      }
      return MapEntry(key, maskName(value));
    });
  }

  static String redactJsonString(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return jsonEncode(redactMap(decoded));
      }
    } catch (_) {
      // Fall through to generic scrubbing.
    }
    return raw
        .replaceAllMapped(
          RegExp(r'"phone"\s*:\s*"[^"]*"', caseSensitive: false),
          (_) => '"phone":"[redacted]"',
        )
        .replaceAllMapped(
          RegExp(r'"customerPhone"\s*:\s*"[^"]*"', caseSensitive: false),
          (_) => '"customerPhone":"[redacted]"',
        )
        .replaceAllMapped(
          RegExp(r'"customerName"\s*:\s*"[^"]*"', caseSensitive: false),
          (_) => '"customerName":"[redacted]"',
        )
        .replaceAllMapped(
          RegExp(r'"ownerName"\s*:\s*"[^"]*"', caseSensitive: false),
          (_) => '"ownerName":"[redacted]"',
        )
        .replaceAllMapped(
          RegExp(r'"ownerPhone"\s*:\s*"[^"]*"', caseSensitive: false),
          (_) => '"ownerPhone":"[redacted]"',
        );
  }
}
