import 'dart:convert';

import 'package:bcrypt/bcrypt.dart';
import 'package:jose/jose.dart';
import 'package:postgres/postgres.dart';

import '../config/env.dart';
import '../db/database.dart';
import '../license/license_service.dart';
import '../models/user_record.dart';
import 'auth_context.dart';

class AuthService {
  AuthService(this._connections, this._license);

  final ConnectionHolder _connections;
  final LicenseService _license;
  Connection get _db => _connections.connection;

  Future<Map<String, dynamic>> login({
    required String enterpriseId,
    required String email,
    required String password,
  }) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT user_id, enterprise_id, email, display_name, password_hash, role, center_id, is_active
        FROM users
        WHERE enterprise_id = @enterpriseId AND email = @email
        LIMIT 1
      '''),
      parameters: {
        'enterpriseId': enterpriseId,
        'email': email.toLowerCase(),
      },
    );

    if (result.isEmpty) {
      throw AuthException('Invalid email or password.');
    }

    final user = UserRecord.fromRow(result.first.toColumnMap());

    if (!user.isActive || !BCrypt.checkpw(password, user.passwordHash)) {
      throw AuthException('Invalid email or password.');
    }

    try {
      await _license.ensureActive(enterpriseId);
    } on LicenseException catch (error) {
      throw AuthException(error.message);
    }

    final accessToken = await _issueToken(
      secret: Env.jwtSecret,
      claims: {
        'userId': user.userId,
        'enterpriseId': user.enterpriseId,
        'role': user.role,
        if (user.centerId != null) 'centerId': user.centerId,
      },
      expiresInSeconds: Env.accessTokenTtlSeconds,
    );

    final refreshToken = await _issueToken(
      secret: Env.jwtRefreshSecret,
      claims: {'userId': user.userId},
      expiresInSeconds: Env.refreshTokenTtlSeconds,
    );

    return {
      'accessToken': accessToken,
      'refreshToken': refreshToken,
      'user': user.toJson(),
    };
  }

  Future<Map<String, dynamic>> me(String accessToken) async {
    final auth = await authenticate(accessToken);
    final user = await _findUserById(auth.userId);
    if (user == null || !user.isActive) {
      throw AuthException('Invalid or expired token.');
    }
    return user.toJson();
  }

  Future<AuthContext> authenticate(String accessToken) async {
    final claims = await _verifyToken(accessToken, Env.jwtSecret);
    final userId = claims['userId'] as String?;
    if (userId == null || userId.isEmpty) {
      throw AuthException('Invalid or expired token.');
    }

    final user = await _findUserById(userId);
    if (user == null || !user.isActive) {
      throw AuthException('Invalid or expired token.');
    }

    try {
      await _license.ensureActive(user.enterpriseId);
    } on LicenseException catch (error) {
      throw AuthException(error.message);
    }

    return AuthContext(
      userId: user.userId,
      enterpriseId: user.enterpriseId,
      role: user.role,
      centerId: user.centerId,
    );
  }

  Future<Map<String, dynamic>> refresh(String refreshToken) async {
    final userId = await _verifyRefreshToken(refreshToken);
    final user = await _findUserById(userId);
    if (user == null || !user.isActive) {
      throw AuthException('Invalid or expired refresh token.');
    }

    final accessToken = await _issueToken(
      secret: Env.jwtSecret,
      claims: {
        'userId': user.userId,
        'enterpriseId': user.enterpriseId,
        'role': user.role,
        if (user.centerId != null) 'centerId': user.centerId,
      },
      expiresInSeconds: Env.accessTokenTtlSeconds,
    );

    return {
      'accessToken': accessToken,
      'refreshToken': refreshToken,
    };
  }

  Future<String> _verifyRefreshToken(String refreshToken) async {
    final claims = await _verifyToken(
      refreshToken,
      Env.jwtRefreshSecret,
      invalidMessage: 'Invalid or expired refresh token.',
    );
    final userId = claims['userId'] as String?;
    if (userId == null || userId.isEmpty) {
      throw AuthException('Invalid or expired refresh token.');
    }
    return userId;
  }

  Future<Map<String, dynamic>> _verifyToken(
    String token,
    String secret, {
    String invalidMessage = 'Invalid or expired token.',
  }) async {
    try {
      final keyStore = JsonWebKeyStore()
        ..addKey(
          JsonWebKey.fromJson({
            'kty': 'oct',
            'k': base64Url.encode(utf8.encode(secret)),
          }),
        );

      final jwt = await JsonWebToken.decodeAndVerify(token, keyStore);
      final violations = jwt.claims.validate();
      if (violations.isNotEmpty) {
        throw AuthException(invalidMessage);
      }

      return jwt.claims.toJson();
    } on AuthException {
      rethrow;
    } catch (_) {
      throw AuthException(invalidMessage);
    }
  }

  Future<UserRecord?> _findUserById(String userId) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT user_id, enterprise_id, email, display_name, password_hash, role, center_id, is_active
        FROM users
        WHERE user_id = @userId
        LIMIT 1
      '''),
      parameters: {'userId': userId},
    );

    if (result.isEmpty) {
      return null;
    }

    return UserRecord.fromRow(result.first.toColumnMap());
  }

  Future<String> _issueToken({
    required String secret,
    required Map<String, dynamic> claims,
    required int expiresInSeconds,
  }) async {
    final now = DateTime.now().toUtc();
    final payload = {
      ...claims,
      'iat': now.millisecondsSinceEpoch ~/ 1000,
      'exp': now.add(Duration(seconds: expiresInSeconds)).millisecondsSinceEpoch ~/
          1000,
    };

    final builder = JsonWebSignatureBuilder()
      ..setProtectedHeader('typ', 'JWT')
      ..jsonContent = payload
      ..addRecipient(
        JsonWebKey.fromJson({
          'kty': 'oct',
          'k': base64Url.encode(utf8.encode(secret)),
        }),
        algorithm: 'HS256',
      );

    return builder.build().toCompactSerialization();
  }
}

class AuthException implements Exception {
  AuthException(this.message);

  final String message;
}
