import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth_context.dart';
import '../auth/auth_service.dart';
import '../http/json_response.dart';
import '../middleware/auth_middleware.dart';
import 'user_service.dart';

const _ownerRoles = ['OWNER'];

Router createUserRouter({
  required UserService userService,
  required AuthService authService,
}) {
  final router = Router();

  router.get(
    '/me',
    withAuth(
      authService: authService,
      handler: (Request request) async {
        try {
          final user = await userService.getMe(request.auth);
          return jsonResponse(200, user);
        } on UserNotFoundException {
          return jsonResponse(404, {'error': 'User not found'});
        }
      },
    ),
  );

  router.get(
    '/',
    withAuthAndRoles(
      authService: authService,
      roles: _ownerRoles,
      handler: (Request request) async {
        final users = await userService.listUsers(request.auth);
        return jsonResponse(200, users);
      },
    ),
  );

  router.post(
    '/',
    withAuthAndRoles(
      authService: authService,
      roles: _ownerRoles,
      handler: (Request request) async {
        try {
          final body =
              jsonDecode(await request.readAsString()) as Map<String, dynamic>;
          final email = body['email'] as String?;
          final displayName = body['displayName'] as String?;
          final password = body['password'] as String?;
          final role = body['role'] as String?;
          final centerId = body['centerId'] as String?;
          final isActive = body['isActive'] as bool? ?? true;

          if (email == null ||
              email.trim().isEmpty ||
              displayName == null ||
              displayName.trim().isEmpty ||
              password == null ||
              password.isEmpty ||
              role == null ||
              role.isEmpty) {
            return jsonResponse(400, {
              'error': 'email, displayName, password, and role are required',
            });
          }

          final user = await userService.createUser(
            auth: request.auth,
            email: email,
            displayName: displayName,
            password: password,
            role: role,
            centerId: centerId,
            isActive: isActive,
          );

          return jsonResponse(201, user);
        } on UserValidationException catch (error) {
          return jsonResponse(400, {'error': error.message});
        } on UserConflictException catch (error) {
          return jsonResponse(409, {'error': error.message});
        } on FormatException {
          return jsonResponse(400, {'error': 'Invalid JSON body'});
        }
      },
    ),
  );

  router.get('/<userId>', (Request request, String userId) async {
    return runWithAuth(
      request,
      authService,
      roles: _ownerRoles,
      action: (authedRequest) async {
        try {
          final user = await userService.getUser(authedRequest.auth, userId);
          return jsonResponse(200, user);
        } on UserNotFoundException {
          return jsonResponse(404, {
            'error': 'User not found',
            'userId': userId,
          });
        }
      },
    );
  });

  router.put('/<userId>', (Request request, String userId) async {
    return runWithAuth(
      request,
      authService,
      roles: _ownerRoles,
      action: (authedRequest) async {
        try {
          final body =
              jsonDecode(await request.readAsString()) as Map<String, dynamic>;

          final user = await userService.updateUser(
            auth: authedRequest.auth,
            userId: userId,
            email: body['email'] as String?,
            displayName: body['displayName'] as String?,
            password: body['password'] as String?,
            role: body['role'] as String?,
            centerId: body['centerId'] as String?,
            isActive: body['isActive'] as bool?,
            clearCenterId: body.containsKey('centerId') && body['centerId'] == null,
          );

          return jsonResponse(200, user);
        } on UserNotFoundException {
          return jsonResponse(404, {
            'error': 'User not found',
            'userId': userId,
          });
        } on UserValidationException catch (error) {
          return jsonResponse(400, {'error': error.message});
        } on UserConflictException catch (error) {
          return jsonResponse(409, {'error': error.message});
        } on FormatException {
          return jsonResponse(400, {'error': 'Invalid JSON body'});
        }
      },
    );
  });

  router.delete('/<userId>', (Request request, String userId) async {
    return runWithAuth(
      request,
      authService,
      roles: _ownerRoles,
      action: (authedRequest) async {
        try {
          await userService.deleteUser(authedRequest.auth, userId);
          return Response(204);
        } on UserNotFoundException {
          return jsonResponse(404, {
            'error': 'User not found',
            'userId': userId,
          });
        } on UserConflictException catch (error) {
          return jsonResponse(409, {'error': error.message});
        }
      },
    );
  });

  return router;
}
