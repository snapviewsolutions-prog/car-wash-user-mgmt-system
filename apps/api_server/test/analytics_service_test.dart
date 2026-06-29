import 'dart:convert';

import 'package:api_server/analytics/analytics_policy.dart';
import 'package:api_server/analytics/analytics_query_models.dart';
import 'package:api_server/analytics/analytics_query_service.dart';
import 'package:api_server/analytics/analytics_routes.dart';
import 'package:api_server/analytics/analytics_service.dart';
import 'package:api_server/auth/auth_context.dart';
import 'package:api_server/auth/auth_service.dart';
import 'package:api_server/config/env.dart';
import 'package:api_server/db/database.dart';
import 'package:api_server/license/license_service.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

void main() {
  group('Analytics', () {
    late Database database;
    late AnalyticsService analyticsService;
    late AnalyticsQueryService analyticsQueryService;
    late AuthService authService;
    late Handler analyticsHandler;

    const ownerAuth = AuthContext(
      userId: 'demo-user-owner',
      enterpriseId: 'demo-enterprise',
      role: 'OWNER',
    );

    setUpAll(() async {
      Env.load();
      database = await Database.open();
      await database.connection.execute('''
        ALTER TABLE enterprises
          ADD COLUMN IF NOT EXISTS supervisor_analytics_enabled BOOLEAN NOT NULL DEFAULT TRUE,
          ADD COLUMN IF NOT EXISTS supervisor_financial_access_enabled BOOLEAN NOT NULL DEFAULT FALSE
      ''');
      analyticsService = AnalyticsService(database.holder);
      analyticsQueryService = analyticsQueryServiceForTests(database.holder);
      authService = AuthService(database.holder, LicenseService(database.holder));
      analyticsHandler = createAnalyticsRouter(
        analyticsService: analyticsService,
        analyticsQueryService: analyticsQueryService,
        authService: authService,
      ).call;
    });

    tearDownAll(() async {
      await database.close();
    });

    test('resolvePeriod builds day and week windows', () {
      final now = DateTime.utc(2026, 6, 21, 15, 30);

      final day = analyticsService.resolvePeriod('day', now: now);
      expect(day.periodStart, DateTime.utc(2026, 6, 21));
      expect(day.periodEnd, DateTime.utc(2026, 6, 22));

      final week = analyticsService.resolvePeriod('week', now: now);
      expect(week.periodStart, DateTime.utc(2026, 6, 15));
      expect(week.periodEnd, DateTime.utc(2026, 6, 22));
    });

    test('query returns dashboard metrics for owner', () async {
      final now = DateTime.utc(2026, 6, 22);
      final request = AnalyticsQueryRequest(
        dateFrom: DateTime.utc(2026, 6, 15),
        dateTo: now,
        centerIds: const ['demo-center-1'],
        compareWith: 'previous_period',
      );

      final result = await analyticsQueryService.query(
        auth: ownerAuth,
        request: request,
      );

      expect(result['cards'], isA<List>());
      expect((result['cards'] as List).length, greaterThanOrEqualTo(1));
      expect(result['pieCharts'], isA<Map>());
      expect(result['outletTable'], isA<List>());
      expect(result['includeFinancial'], isTrue);
      expect(result['includeOperations'], isTrue);
    });

    test('supervisor is scoped to assigned center', () async {
      const supervisorAuth = AuthContext(
        userId: 'demo-user-supervisor',
        enterpriseId: 'demo-enterprise',
        role: 'SUPERVISOR',
        centerId: 'demo-center-1',
      );

      final request = AnalyticsQueryRequest(
        dateFrom: DateTime.utc(2026, 6, 15),
        dateTo: DateTime.utc(2026, 6, 22),
        centerIds: const ['demo-center-1'],
      );

      final result = await analyticsQueryService.query(
        auth: supervisorAuth,
        request: request,
      );

      expect(result['includeFinancial'], isFalse);
      expect(result['includeOperations'], isTrue);
      expect(result['singleCenterScope'], isTrue);
    });

    test('supervisor cannot query another center', () async {
      const supervisorAuth = AuthContext(
        userId: 'demo-user-supervisor',
        enterpriseId: 'demo-enterprise',
        role: 'SUPERVISOR',
        centerId: 'demo-center-1',
      );

      final request = AnalyticsQueryRequest(
        dateFrom: DateTime.utc(2026, 6, 15),
        dateTo: DateTime.utc(2026, 6, 22),
        centerIds: const ['other-center'],
      );

      expect(
        () => analyticsQueryService.query(auth: supervisorAuth, request: request),
        throwsA(isA<AnalyticsPolicyException>()),
      );
    });

    test('daily summary returns outlet cards for owner', () async {
      final result = await analyticsQueryService.dailySummary(
        auth: ownerAuth,
        request: DailySummaryRequest(
          date: DateTime.utc(2026, 6, 22),
          centerId: 'demo-center-1',
        ),
      );

      expect(result['date'], '2026-06-22');
      expect(result['includeFinancial'], isTrue);
      expect(result['outlets'], isA<List>());
      final outlets = result['outlets'] as List;
      expect(outlets, isNotEmpty);
      expect(outlets.first['centerId'], 'demo-center-1');
      expect(outlets.first['totalCollected'], isA<num>());
      expect(outlets.first['vehiclesByJobType'], isA<List>());
    });

    test('supervisor daily summary hides financial fields by default', () async {
      const supervisorAuth = AuthContext(
        userId: 'demo-user-supervisor',
        enterpriseId: 'demo-enterprise',
        role: 'SUPERVISOR',
        centerId: 'demo-center-1',
      );

      final result = await analyticsQueryService.dailySummary(
        auth: supervisorAuth,
        request: DailySummaryRequest(date: DateTime.utc(2026, 6, 22)),
      );

      expect(result['includeFinancial'], isFalse);
      expect(result['includeOperations'], isTrue);
      final outlet = (result['outlets'] as List).first as Map<String, dynamic>;
      expect(outlet.containsKey('totalCollected'), isFalse);
      expect(outlet['vehicleCount'], isA<int>());
    });

    test('owner can access analytics status and query', () async {
      final login = await authService.login(
        enterpriseId: 'demo-enterprise',
        email: 'owner@demo.local',
        password: 'Demo123!',
      );
      final token = login['accessToken'] as String;

      final statusResponse = await analyticsHandler(
        Request(
          'GET',
          Uri.parse('http://localhost/status'),
          headers: {'Authorization': 'Bearer $token'},
        ),
      );
      expect(statusResponse.statusCode, 200);

      final queryResponse = await analyticsHandler(
        Request(
          'POST',
          Uri.parse('http://localhost/query'),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'dateFrom': '2026-06-15T00:00:00.000Z',
            'dateTo': '2026-06-22T00:00:00.000Z',
            'centerIds': ['demo-center-1'],
          }),
        ),
      );
      expect(queryResponse.statusCode, 200);
    });

    test('technician token is rejected by analytics routes', () async {
      final login = await authService.login(
        enterpriseId: 'demo-enterprise',
        email: 'tech@demo.local',
        password: 'Demo123!',
      );
      final token = login['accessToken'] as String;

      for (final path in [
        '/status',
        '/summary?period=week&centerId=demo-center-1',
      ]) {
        final response = await analyticsHandler(
          Request(
            'GET',
            Uri.parse('http://localhost$path'),
            headers: {'Authorization': 'Bearer $token'},
          ),
        );
        expect(response.statusCode, 403, reason: path);
      }
    });

    test('policy service defaults supervisor financial access to false', () {
      final policy = AnalyticsPolicyService();
      final access = policy.resolveAccess(
        auth: const AuthContext(
          userId: 'demo-user-supervisor',
          enterpriseId: 'demo-enterprise',
          role: 'SUPERVISOR',
          centerId: 'demo-center-1',
        ),
        settings: EnterpriseAnalyticsSettings(
          supervisorAnalyticsEnabled: true,
          supervisorFinancialAccessEnabled: false,
        ),
      );

      expect(access.canViewOperations, isTrue);
      expect(access.canViewFinancial, isFalse);
    });
  });
}
