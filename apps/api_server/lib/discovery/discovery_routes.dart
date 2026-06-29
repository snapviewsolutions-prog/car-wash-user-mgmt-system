import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../enterprise/enrollment_service.dart';
import '../http/json_response.dart';
import 'discovery_service.dart';

Router createDiscoveryRouter({
  required DiscoveryService discoveryService,
  required EnrollmentService enrollmentService,
}) {
  final router = Router();

  router.post('/activate', (Request request) async {
    try {
      final body =
          jsonDecode(await request.readAsString()) as Map<String, dynamic>;
      final enterpriseId = body['enterpriseId'] as String?;
      if (enterpriseId == null || enterpriseId.trim().isEmpty) {
        return jsonResponse(400, {'error': 'enterpriseId is required'});
      }

      final result = await discoveryService.activate(
        enterpriseId: enterpriseId.trim(),
        installCode: body['installCode'] as String?,
      );
      return jsonResponse(200, result);
    } on FormatException {
      return jsonResponse(400, {'error': 'Invalid JSON body'});
    } on DiscoveryException catch (error) {
      return jsonResponse(_statusForDiscovery(error.code), {
        'error': error.message,
        'code': error.code,
      });
    }
  });

  router.post('/resolve', (Request request) async {
    try {
      final body =
          jsonDecode(await request.readAsString()) as Map<String, dynamic>;
      final enterpriseId = body['enterpriseId'] as String?;
      if (enterpriseId == null || enterpriseId.trim().isEmpty) {
        return jsonResponse(400, {'error': 'enterpriseId is required'});
      }

      final result =
          await discoveryService.resolveActivated(enterpriseId.trim());
      return jsonResponse(200, result);
    } on FormatException {
      return jsonResponse(400, {'error': 'Invalid JSON body'});
    } on DiscoveryException catch (error) {
      return jsonResponse(_statusForDiscovery(error.code), {
        'error': error.message,
        'code': error.code,
      });
    }
  });

  router.post('/verify-enrollment', (Request request) async {
    try {
      final body =
          jsonDecode(await request.readAsString()) as Map<String, dynamic>;
      final token = body['token'] as String?;
      if (token == null || token.trim().isEmpty) {
        return jsonResponse(400, {'error': 'token is required'});
      }

      final verified = await enrollmentService.verifyEnrollmentToken(token.trim());
      final result = await discoveryService.resolveActivated(
        verified['enterpriseId'] as String,
      );
      return jsonResponse(200, result);
    } on FormatException {
      return jsonResponse(400, {'error': 'Invalid JSON body'});
    } on EnrollmentException catch (error) {
      return jsonResponse(401, {'error': error.message, 'code': 'ENROLLMENT_INVALID'});
    } on DiscoveryException catch (error) {
      return jsonResponse(_statusForDiscovery(error.code), {
        'error': error.message,
        'code': error.code,
      });
    }
  });

  return router;
}

int _statusForDiscovery(String code) {
  return switch (code) {
    'ENTERPRISE_NOT_FOUND' => 404,
    'INSTALL_CODE_REQUIRED' || 'INSTALL_CODE_INVALID' || 'NOT_ACTIVATED' => 403,
    'LICENSE_EXPIRED' || 'LICENSE_SUSPENDED' => 402,
    _ => 400,
  };
}
