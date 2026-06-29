import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth_context.dart';
import '../auth/auth_service.dart';
import '../config/env.dart';
import '../http/json_response.dart';
import '../middleware/auth_middleware.dart';
import 'analytics_export_service.dart';
import 'analytics_policy.dart';
import 'analytics_query_backend.dart';
import 'analytics_query_models.dart';
import 'analytics_query_service.dart';
import 'analytics_service.dart';

const _analyticsRoles = ['OWNER', 'SUPERVISOR'];

Router createAnalyticsRouter({
  required AnalyticsService analyticsService,
  required AnalyticsQueryService analyticsQueryService,
  required AuthService authService,
  AnalyticsExportService? analyticsExportService,
}) {
  final router = Router();

  router.get(
    '/status',
    withAuthAndRoles(
      authService: authService,
      roles: _analyticsRoles,
      handler: (Request request) async {
        try {
          final status = await analyticsQueryService.getStatus(auth: request.auth);
          return jsonResponse(200, status);
        } on AnalyticsPolicyException catch (error) {
          return jsonResponse(403, {'error': error.message});
        }
      },
    ),
  );

  router.post(
    '/query',
    withAuthAndRoles(
      authService: authService,
      roles: _analyticsRoles,
      handler: (Request request) async {
        try {
          final body = await request.readAsString();
          final json = jsonDecode(body) as Map<String, dynamic>;
          final queryRequest = AnalyticsQueryRequest.fromJson(json);
          final data = await analyticsQueryService.query(
            auth: request.auth,
            request: queryRequest,
          );
          return jsonResponse(200, data);
        } on AnalyticsQueryValidationException catch (error) {
          return jsonResponse(400, {'error': error.message});
        } on AnalyticsPolicyException catch (error) {
          return jsonResponse(403, {'error': error.message});
        } on AnalyticsBackendNotConfiguredException {
          return jsonResponse(503, {
            'error': 'ANALYTICS_NOT_CONFIGURED',
            'message': 'AWS Athena analytics is not configured or dataset is unavailable.',
          });
        } on FormatException {
          return jsonResponse(400, {'error': 'Invalid JSON body'});
        }
      },
    ),
  );

  router.post(
    '/daily-summary',
    withAuthAndRoles(
      authService: authService,
      roles: _analyticsRoles,
      handler: (Request request) async {
        try {
          final body = await request.readAsString();
          final json = jsonDecode(body) as Map<String, dynamic>;
          final summaryRequest = DailySummaryRequest.fromJson(json);
          final data = await analyticsQueryService.dailySummary(
            auth: request.auth,
            request: summaryRequest,
          );
          return jsonResponse(200, data);
        } on AnalyticsQueryValidationException catch (error) {
          return jsonResponse(400, {'error': error.message});
        } on AnalyticsPolicyException catch (error) {
          return jsonResponse(403, {'error': error.message});
        } on AnalyticsBackendNotConfiguredException {
          return jsonResponse(503, {
            'error': 'ANALYTICS_NOT_CONFIGURED',
            'message': 'AWS Athena analytics is not configured or dataset is unavailable.',
          });
        } on FormatException {
          return jsonResponse(400, {'error': 'Invalid JSON body'});
        }
      },
    ),
  );

  router.get(
    '/summary',
    withAuthAndRoles(
      authService: authService,
      roles: _analyticsRoles,
      handler: (Request request) async {
        return _handleLegacyAnalyticsRequest(
          request: request,
          analyticsQueryService: analyticsQueryService,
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
        return _handleLegacyAnalyticsRequest(
          request: request,
          analyticsQueryService: analyticsQueryService,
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
        return _handleLegacyAnalyticsRequest(
          request: request,
          analyticsQueryService: analyticsQueryService,
          action: (auth, period, centerId) => analyticsService.getUserPerformance(
            auth: auth,
            period: period,
            centerId: centerId,
          ),
          stripRevenue: true,
        );
      },
    ),
  );

  router.post(
    '/export',
    (Request request) async {
      final secret = Env.analyticsExportSchedulerSecret;
      if (secret == null || secret.isEmpty) {
        return jsonResponse(503, {
          'error': 'ANALYTICS_EXPORT_NOT_CONFIGURED',
        });
      }
      final header = request.headers['x-analytics-export-secret'];
      if (header != secret) {
        return jsonResponse(403, {'error': 'Forbidden'});
      }

      try {
        final exportService = analyticsExportService;
        if (exportService == null) {
          return jsonResponse(500, {'error': 'Export service unavailable'});
        }
        final dateParam = request.url.queryParameters['date'];
        final exportDate = dateParam == null || dateParam.isEmpty
            ? null
            : DateTime.parse('${dateParam.trim()}T00:00:00.000Z');
        final result = await exportService.exportForDate(exportDate: exportDate);
        return jsonResponse(200, {
          'exportDate': result.exportDate,
          'jobsRowCount': result.jobsRowCount,
          'objectKeys': result.objectKeys,
        });
      } catch (error) {
        return jsonResponse(500, {'error': error.toString()});
      }
    },
  );

  return router;
}

Future<Response> _handleLegacyAnalyticsRequest({
  required Request request,
  required AnalyticsQueryService analyticsQueryService,
  required Future<Map<String, dynamic>> Function(
    AuthContext auth,
    String period,
    String? centerId,
  ) action,
  bool stripRevenue = false,
}) async {
  try {
    if (!analyticsQueryService.isReady) {
      return jsonResponse(503, {
        'error': 'ANALYTICS_NOT_CONFIGURED',
        'message': 'Legacy analytics endpoints require AWS Athena to be live.',
      });
    }

    final period = request.url.queryParameters['period'];
    if (period == null || period.isEmpty) {
      return jsonResponse(400, {'error': 'period query parameter is required'});
    }

    final centerId = request.url.queryParameters['centerId'];
    final data = await action(request.auth, period, centerId);

    if (stripRevenue && request.auth.role == 'SUPERVISOR') {
      final settings = await analyticsQueryService.loadSettings(
        request.auth.enterpriseId,
      );
      if (!settings.supervisorFinancialAccessEnabled) {
        if (data.containsKey('revenue')) {
          data.remove('revenue');
        }
        final users = data['users'];
        if (users is List) {
          for (final user in users) {
            if (user is Map<String, dynamic>) {
              user.remove('revenueHandled');
            }
          }
        }
      }
    }

    return jsonResponse(200, data);
  } on AnalyticsValidationException catch (error) {
    return jsonResponse(400, {'error': error.message});
  }
}
