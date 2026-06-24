import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth_context.dart';
import '../auth/auth_service.dart';
import '../http/json_response.dart';
import '../middleware/auth_middleware.dart';
import 'analytics_service.dart';

const _analyticsRoles = ['OWNER', 'SUPERVISOR'];

Router createAnalyticsRouter({
  required AnalyticsService analyticsService,
  required AuthService authService,
}) {
  final router = Router();

  router.get(
    '/summary',
    withAuthAndRoles(
      authService: authService,
      roles: _analyticsRoles,
      handler: (Request request) async {
        return _handleAnalyticsRequest(
          request: request,
          analyticsService: analyticsService,
          action: (auth, period, centerId) => analyticsService.getSummary(
            auth: auth,
            period: period,
            centerId: centerId,
          ),
        );
      },
    ),
  );

  router.get(
    '/bay-utilization',
    withAuthAndRoles(
      authService: authService,
      roles: _analyticsRoles,
      handler: (Request request) async {
        return _handleAnalyticsRequest(
          request: request,
          analyticsService: analyticsService,
          action: (auth, period, centerId) => analyticsService.getBayUtilization(
            auth: auth,
            period: period,
            centerId: centerId,
          ),
        );
      },
    ),
  );

  router.get(
    '/user-performance',
    withAuthAndRoles(
      authService: authService,
      roles: _analyticsRoles,
      handler: (Request request) async {
        return _handleAnalyticsRequest(
          request: request,
          analyticsService: analyticsService,
          action: (auth, period, centerId) => analyticsService.getUserPerformance(
            auth: auth,
            period: period,
            centerId: centerId,
          ),
        );
      },
    ),
  );

  return router;
}

Future<Response> _handleAnalyticsRequest({
  required Request request,
  required AnalyticsService analyticsService,
  required Future<Map<String, dynamic>> Function(
    AuthContext auth,
    String period,
    String? centerId,
  ) action,
}) async {
  try {
    final period = request.url.queryParameters['period'];
    if (period == null || period.isEmpty) {
      return jsonResponse(400, {'error': 'period query parameter is required'});
    }

    final centerId = request.url.queryParameters['centerId'];
    final data = await action(request.auth, period, centerId);
    return jsonResponse(200, data);
  } on AnalyticsValidationException catch (error) {
    return jsonResponse(400, {'error': error.message});
  }
}
