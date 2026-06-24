import 'package:api_server/analytics/analytics_routes.dart';
import 'package:api_server/analytics/analytics_service.dart';
import 'package:api_server/auth/auth_context.dart';
import 'package:api_server/auth/auth_service.dart';
import 'package:api_server/config/env.dart';
import 'package:api_server/db/database.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

void main() {
  group('AnalyticsService', () {
    late Database database;
    late AnalyticsService analyticsService;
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
      analyticsService = AnalyticsService(database.holder);
      authService = AuthService(database.holder);
      analyticsHandler = createAnalyticsRouter(
        analyticsService: analyticsService,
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

    test('summary returns completed job totals for center', () async {
      final summary = await analyticsService.getSummary(
        auth: ownerAuth,
        period: 'week',
        centerId: 'demo-center-1',
      );

      final sqlResult = await database.connection.execute(
        Sql.named('''
          SELECT COUNT(*)::int AS jobs_count,
                 COALESCE(SUM(price), 0) AS revenue
          FROM jobs
          WHERE enterprise_id = @enterpriseId
            AND center_id = @centerId
            AND status = 'Completed'
            AND completed_at >= @periodStart::timestamptz
            AND completed_at < @periodEnd::timestamptz
        '''),
        parameters: {
          'enterpriseId': 'demo-enterprise',
          'centerId': 'demo-center-1',
          'periodStart': summary['periodStart'],
          'periodEnd': summary['periodEnd'],
        },
      );

      final sqlRow = sqlResult.first.toColumnMap();
      expect(summary['jobsCount'], greaterThanOrEqualTo(2));
      expect(summary['jobsCount'], sqlRow['jobs_count']);
      expect(summary['revenue'], _parseNum(sqlRow['revenue']));
      expect(summary['revenue'], greaterThanOrEqualTo(600));
    });

    test('bay utilization reflects completed job durations', () async {
      final utilization = await analyticsService.getBayUtilization(
        auth: ownerAuth,
        period: 'week',
        centerId: 'demo-center-1',
      );

      final bays = utilization['bays'] as List<dynamic>;
      expect(bays, isNotEmpty);

      final bay1 = bays.firstWhere(
        (bay) => (bay as Map<String, dynamic>)['bayId'] == 'demo-bay-1',
      ) as Map<String, dynamic>;

      expect(bay1['occupiedMinutes'], greaterThan(0));
      expect(bay1['utilization'], greaterThan(0));
      expect(bay1['availableMinutes'], greaterThan(bay1['occupiedMinutes']));
    });

    test('user performance lists technician with completed jobs', () async {
      final performance = await analyticsService.getUserPerformance(
        auth: ownerAuth,
        period: 'week',
        centerId: 'demo-center-1',
      );

      final users = performance['users'] as List<dynamic>;
      final tech = users.cast<Map<String, dynamic>>().firstWhere(
            (user) => user['userId'] == 'demo-user-tech',
          );

      expect(tech['jobsCompleted'], greaterThanOrEqualTo(2));
      expect(tech['revenueHandled'], greaterThanOrEqualTo(600));
    });

    test('technician token is rejected by analytics routes', () async {
      final login = await authService.login(
        enterpriseId: 'demo-enterprise',
        email: 'tech@demo.local',
        password: 'Demo123!',
      );
      final token = login['accessToken'] as String;

      for (final path in [
        '/summary?period=week&centerId=demo-center-1',
        '/bay-utilization?period=week&centerId=demo-center-1',
        '/user-performance?period=week&centerId=demo-center-1',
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

    test('owner token can access analytics endpoints', () async {
      final login = await authService.login(
        enterpriseId: 'demo-enterprise',
        email: 'owner@demo.local',
        password: 'Demo123!',
      );
      final token = login['accessToken'] as String;

      for (final path in [
        '/summary?period=week&centerId=demo-center-1',
        '/bay-utilization?period=week&centerId=demo-center-1',
        '/user-performance?period=week&centerId=demo-center-1',
      ]) {
        final response = await analyticsHandler(
          Request(
            'GET',
            Uri.parse('http://localhost$path'),
            headers: {'Authorization': 'Bearer $token'},
          ),
        );
        expect(response.statusCode, 200, reason: path);
      }
    });
  });
}

num _parseNum(dynamic value) {
  if (value is num) {
    return value;
  }
  return num.parse(value.toString());
}
