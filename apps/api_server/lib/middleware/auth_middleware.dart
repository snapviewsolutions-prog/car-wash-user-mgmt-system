import 'package:shelf/shelf.dart';

import '../auth/auth_context.dart';
import '../auth/auth_service.dart';
import '../http/json_response.dart';

String? bearerToken(Request request) {
  final authorization = request.headers['Authorization'];
  if (authorization == null || !authorization.startsWith('Bearer ')) {
    return null;
  }

  final token = authorization.substring('Bearer '.length).trim();
  return token.isEmpty ? null : token;
}

Middleware authMiddleware(AuthService authService) {
  return (Handler innerHandler) {
    return (Request request) async {
      final token = bearerToken(request);
      if (token == null) {
        return jsonResponse(401, {'error': 'Authorization required'});
      }

      try {
        final auth = await authService.authenticate(token);
        return innerHandler(request.change(context: {authContextKey: auth}));
      } on AuthException catch (error) {
        return jsonResponse(401, {'error': error.message});
      }
    };
  };
}

Middleware requireRole(List<String> allowedRoles) {
  return (Handler innerHandler) {
    return (Request request) {
      final auth = request.context[authContextKey] as AuthContext?;
      if (auth == null) {
        return jsonResponse(401, {'error': 'Authorization required'});
      }

      if (!allowedRoles.contains(auth.role)) {
        return jsonResponse(403, {
          'error': 'Insufficient role',
          'required': allowedRoles,
          'role': auth.role,
        });
      }

      return innerHandler(request);
    };
  };
}

Future<Response> runWithAuth(
  Request request,
  AuthService authService, {
  List<String>? roles,
  required Future<Response> Function(Request authedRequest) action,
}) async {
  final token = bearerToken(request);
  if (token == null) {
    return jsonResponse(401, {'error': 'Authorization required'});
  }

  try {
    final auth = await authService.authenticate(token);
    if (roles != null && !roles.contains(auth.role)) {
      return jsonResponse(403, {
        'error': 'Insufficient role',
        'required': roles,
        'role': auth.role,
      });
    }

    final authedRequest =
        request.change(context: {authContextKey: auth});
    return action(authedRequest);
  } on AuthException catch (error) {
    return jsonResponse(401, {'error': error.message});
  }
}

Handler withAuth({
  required AuthService authService,
  required Handler handler,
}) {
  return Pipeline()
      .addMiddleware(authMiddleware(authService))
      .addHandler(handler);
}

Handler withAuthAndRoles({
  required AuthService authService,
  required List<String> roles,
  required Handler handler,
}) {
  return Pipeline()
      .addMiddleware(authMiddleware(authService))
      .addMiddleware(requireRole(roles))
      .addHandler(handler);
}
