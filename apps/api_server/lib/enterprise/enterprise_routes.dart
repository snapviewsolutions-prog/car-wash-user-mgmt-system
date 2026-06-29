import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth_context.dart';
import '../auth/auth_service.dart';
import '../http/json_response.dart';
import '../middleware/auth_middleware.dart';
import 'enrollment_service.dart';
import 'enterprise_service.dart';

const _ownerRoles = ['OWNER'];

Router createEnterpriseRouter({
  required EnterpriseService enterpriseService,
  required EnrollmentService enrollmentService,
  required AuthService authService,
}) {
  final router = Router();

  router.get('/<enterpriseId>/bootstrap', (Request request, String enterpriseId) async {
    try {
      final bootstrap = await enterpriseService.getBootstrap(enterpriseId);
      return jsonResponse(200, bootstrap);
    } on EnterpriseNotFoundException {
      return jsonResponse(404, {
        'error': 'Enterprise not found',
        'enterpriseId': enterpriseId,
      });
    }
  });

  router.post(
    '/analytics-settings',
    withAuthAndRoles(
      authService: authService,
      roles: _ownerRoles,
      handler: (Request request) async {
        try {
          final body = await request.readAsString();
          final json = body.isEmpty
              ? <String, dynamic>{}
              : jsonDecode(body) as Map<String, dynamic>;
          final updated = await enterpriseService.updateAnalyticsSettings(
            enterpriseId: request.auth.enterpriseId,
            supervisorAnalyticsEnabled: json['supervisorAnalyticsEnabled'] as bool?,
            supervisorFinancialAccessEnabled:
                json['supervisorFinancialAccessEnabled'] as bool?,
          );
          return jsonResponse(200, updated);
        } on EnterpriseNotFoundException {
          return jsonResponse(404, {'error': 'Enterprise not found'});
        } on FormatException {
          return jsonResponse(400, {'error': 'Invalid JSON body'});
        }
      },
    ),
  );

  router.post(
    '/device-enrollment',
    withAuthAndRoles(
      authService: authService,
      roles: _ownerRoles,
      handler: (Request request) async {
        try {
          final apiBaseUrl =
              await enterpriseService.resolveApiBaseUrl(request.auth.enterpriseId);
          final payload = await enrollmentService.createDeviceEnrollmentPayload(
            enterpriseId: request.auth.enterpriseId,
            apiBaseUrl: apiBaseUrl,
          );
          return jsonResponse(200, payload);
        } on EnterpriseNotFoundException {
          return jsonResponse(404, {'error': 'Enterprise not found'});
        } on FormatException {
          return jsonResponse(400, {'error': 'Invalid JSON body'});
        }
      },
    ),
  );

  return router;
}
