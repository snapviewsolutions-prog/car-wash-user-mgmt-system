import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../http/json_response.dart';
import '../middleware/auth_middleware.dart';
import 'auth_service.dart';

Router createAuthRouter(AuthService authService) {
  final router = Router();

  router.get('/me', (Request request) async {
    final token = bearerToken(request);
    if (token == null) {
      return jsonResponse(401, {'error': 'Authorization required'});
    }

    try {
      final user = await authService.me(token);
      return jsonResponse(200, user);
    } on AuthException catch (error) {
      return jsonResponse(401, {'error': error.message});
    }
  });

  router.post('/refresh', (Request request) async {
    try {
      final body = jsonDecode(await request.readAsString()) as Map<String, dynamic>;
      final refreshToken = body['refreshToken'] as String?;

      if (refreshToken == null || refreshToken.isEmpty) {
        return jsonResponse(400, {'error': 'refreshToken is required'});
      }

      final result = await authService.refresh(refreshToken);
      return jsonResponse(200, result);
    } on AuthException catch (error) {
      return jsonResponse(401, {'error': error.message});
    } on FormatException {
      return jsonResponse(400, {'error': 'Invalid JSON body'});
    }
  });

  router.post('/login', (Request request) async {
    try {
      final body = jsonDecode(await request.readAsString()) as Map<String, dynamic>;
      final enterpriseId = body['enterpriseId'] as String?;
      final email = body['email'] as String?;
      final password = body['password'] as String?;

      if (enterpriseId == null ||
          enterpriseId.isEmpty ||
          email == null ||
          email.isEmpty ||
          password == null ||
          password.isEmpty) {
        return jsonResponse(400, {
          'error': 'enterpriseId, email, and password are required',
        });
      }

      final result = await authService.login(
        enterpriseId: enterpriseId,
        email: email,
        password: password,
      );

      return jsonResponse(200, result);
    } on AuthException catch (error) {
      return jsonResponse(401, {'error': error.message});
    } on FormatException {
      return jsonResponse(400, {'error': 'Invalid JSON body'});
    }
  });

  return router;
}
