import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../domain/entities/user.dart';
import '../auth_adapter.dart';
import 'dio_client.dart';

class RestAuthAdapter implements AuthAdapter {
  RestAuthAdapter(this._client);

  final DioClient _client;

  @override
  void setAccessToken(String? token) {
    _client.setAccessToken(token);
  }

  @override
  Future<AuthResult> login({
    required String enterpriseId,
    required String email,
    required String password,
  }) async {
    try {
      final response = await _client.dio.post<Map<String, dynamic>>(
        '/auth/login',
        data: {
          'enterpriseId': enterpriseId,
          'email': email,
          'password': password,
        },
      );
      final data = response.data!;
      final tokens = AuthTokens.fromJson(data);
      final user = User.fromJson(data['user'] as Map<String, dynamic>);
      setAccessToken(tokens.accessToken);
      return AuthResult(tokens: tokens, user: user);
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<User> me() async {
    try {
      final response = await _client.dio.get<Map<String, dynamic>>('/auth/me');
      return User.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<AuthTokens> refresh(String refreshToken) async {
    try {
      final response = await _client.dio.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: {'refreshToken': refreshToken},
      );
      final tokens = AuthTokens.fromJson(response.data!);
      setAccessToken(tokens.accessToken);
      return tokens;
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }
}

String encodeUserJson(User user) => jsonEncode(user.toJson());

User decodeUserJson(String raw) => User.fromJson(jsonDecode(raw) as Map<String, dynamic>);

String encodeTokensJson(AuthTokens tokens) => jsonEncode({
  'accessToken': tokens.accessToken,
  'refreshToken': tokens.refreshToken,
});

AuthTokens decodeTokensJson(String raw) =>
    AuthTokens.fromJson(jsonDecode(raw) as Map<String, dynamic>);
