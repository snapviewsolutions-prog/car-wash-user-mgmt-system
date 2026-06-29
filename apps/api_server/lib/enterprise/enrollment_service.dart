import 'dart:convert';

import 'package:jose/jose.dart';

import '../config/env.dart';

class EnrollmentService {
  static const payloadVersion = 1;
  static const enrollmentTtlSeconds = 86400;

  Future<Map<String, dynamic>> createDeviceEnrollmentPayload({
    required String enterpriseId,
    required String apiBaseUrl,
  }) async {
    final expiresAt =
        DateTime.now().toUtc().add(const Duration(seconds: enrollmentTtlSeconds));
    final token = await _issueEnrollmentToken(
      enterpriseId: enterpriseId,
      apiBaseUrl: apiBaseUrl,
      expiresAt: expiresAt,
    );

    final payload = <String, dynamic>{
      'v': payloadVersion,
      'type': 'device_enrollment',
      'enterpriseId': enterpriseId,
      'apiBaseUrl': apiBaseUrl,
      'token': token,
      'exp': expiresAt.millisecondsSinceEpoch ~/ 1000,
    };

    return {
      'qrPayload': jsonEncode(payload),
      'expiresAt': expiresAt.toIso8601String(),
      'enterpriseId': enterpriseId,
      'apiBaseUrl': apiBaseUrl,
    };
  }

  Future<Map<String, dynamic>> verifyEnrollmentToken(String token) async {
    final claims = await _verifyEnrollmentToken(token);
    final enterpriseId = claims['enterpriseId'] as String?;
    final apiBaseUrl = claims['apiBaseUrl'] as String?;
    if (enterpriseId == null ||
        enterpriseId.isEmpty ||
        apiBaseUrl == null ||
        apiBaseUrl.isEmpty) {
      throw EnrollmentException('Invalid enrollment token.');
    }
    return {
      'enterpriseId': enterpriseId,
      'apiBaseUrl': apiBaseUrl,
    };
  }

  Future<String> _issueEnrollmentToken({
    required String enterpriseId,
    required String apiBaseUrl,
    required DateTime expiresAt,
  }) async {
    final now = DateTime.now().toUtc();
    final builder = JsonWebSignatureBuilder()
      ..setProtectedHeader('typ', 'JWT')
      ..jsonContent = {
        'type': 'device_enrollment',
        'enterpriseId': enterpriseId,
        'apiBaseUrl': apiBaseUrl,
        'iat': now.millisecondsSinceEpoch ~/ 1000,
        'exp': expiresAt.millisecondsSinceEpoch ~/ 1000,
      }
      ..addRecipient(
        JsonWebKey.fromJson({
          'kty': 'oct',
          'k': base64Url.encode(utf8.encode(Env.jwtSecret)),
        }),
        algorithm: 'HS256',
      );

    return builder.build().toCompactSerialization();
  }

  Future<Map<String, dynamic>> _verifyEnrollmentToken(String token) async {
    try {
      final keyStore = JsonWebKeyStore()
        ..addKey(
          JsonWebKey.fromJson({
            'kty': 'oct',
            'k': base64Url.encode(utf8.encode(Env.jwtSecret)),
          }),
        );

      final jwt = await JsonWebToken.decodeAndVerify(token, keyStore);
      final violations = jwt.claims.validate();
      if (violations.isNotEmpty) {
        throw EnrollmentException('Invalid or expired enrollment token.');
      }

      final payload = jwt.claims.toJson();
      if (payload['type'] != 'device_enrollment') {
        throw EnrollmentException('Invalid enrollment token.');
      }
      return payload;
    } on EnrollmentException {
      rethrow;
    } catch (_) {
      throw EnrollmentException('Invalid or expired enrollment token.');
    }
  }
}

class EnrollmentException implements Exception {
  EnrollmentException(this.message);

  final String message;
}
