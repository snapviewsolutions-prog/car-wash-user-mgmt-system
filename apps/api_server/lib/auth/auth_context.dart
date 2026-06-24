import 'package:shelf/shelf.dart';

class AuthContext {
  const AuthContext({
    required this.userId,
    required this.enterpriseId,
    required this.role,
    this.centerId,
  });

  final String userId;
  final String enterpriseId;
  final String role;
  final String? centerId;
}

const authContextKey = 'auth';

extension RequestAuth on Request {
  AuthContext get auth => context[authContextKey] as AuthContext;
}
