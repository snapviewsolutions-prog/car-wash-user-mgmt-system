import '../../domain/entities/user.dart';

abstract class AuthAdapter {
  Future<AuthResult> login({
    required String enterpriseId,
    required String email,
    required String password,
  });

  Future<User> me();

  Future<AuthTokens> refresh(String refreshToken);

  void setAccessToken(String? token);
}
