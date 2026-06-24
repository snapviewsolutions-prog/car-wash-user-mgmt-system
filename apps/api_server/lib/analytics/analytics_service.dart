import 'package:postgres/postgres.dart';

import '../auth/auth_context.dart';
import '../db/database.dart';

class AnalyticsPeriod {
  const AnalyticsPeriod({
    required this.label,
    required this.periodStart,
    required this.periodEnd,
  });

  final String label;
  final DateTime periodStart;
  final DateTime periodEnd;

  int get availableMinutes =>
      periodEnd.difference(periodStart).inMinutes.clamp(1, 1 << 31);
}

class AnalyticsService {
  AnalyticsService(this._connections);

  final ConnectionHolder _connections;
  Connection get _db => _connections.connection;

  static const _allowedPeriods = {'day', 'week'};

  AnalyticsPeriod resolvePeriod(String period, {DateTime? now}) {
    if (!_allowedPeriods.contains(period)) {
      throw AnalyticsValidationException(
        'period must be one of: ${_allowedPeriods.join(', ')}',
      );
    }

    final anchor = now ?? DateTime.now().toUtc();
    final dayStart = DateTime.utc(anchor.year, anchor.month, anchor.day);

    if (period == 'day') {
      return AnalyticsPeriod(
        label: period,
        periodStart: dayStart,
        periodEnd: dayStart.add(const Duration(days: 1)),
      );
    }

    return AnalyticsPeriod(
      label: period,
      periodStart: dayStart.subtract(const Duration(days: 6)),
      periodEnd: dayStart.add(const Duration(days: 1)),
    );
  }

  Future<Map<String, dynamic>> getSummary({
    required AuthContext auth,
    required String period,
    String? centerId,
    DateTime? now,
  }) async {
    final window = resolvePeriod(period, now: now);
    if (centerId != null && centerId.isNotEmpty) {
      await _validateCenter(auth.enterpriseId, centerId);
    }

    final result = await _db.execute(
      Sql.named('''
        SELECT COUNT(*)::int AS jobs_count,
               COALESCE(SUM(price), 0) AS revenue
        FROM jobs
        WHERE enterprise_id = @enterpriseId
          AND status = 'Completed'
          AND completed_at >= @periodStart
          AND completed_at < @periodEnd
          AND (
            @centerId::text IS NULL
            OR center_id = @centerId
          )
      '''),
      parameters: {
        'enterpriseId': auth.enterpriseId,
        'periodStart': window.periodStart,
        'periodEnd': window.periodEnd,
        'centerId': _nullableParam(centerId),
      },
    );

    final row = result.first.toColumnMap();
    return {
      'centerId': centerId,
      'period': window.label,
      'periodStart': _formatTimestamp(window.periodStart),
      'periodEnd': _formatTimestamp(window.periodEnd),
      'jobsCount': row['jobs_count'] as int,
      'revenue': _parseNum(row['revenue']),
    };
  }

  Future<Map<String, dynamic>> getBayUtilization({
    required AuthContext auth,
    required String period,
    String? centerId,
    DateTime? now,
  }) async {
    final window = resolvePeriod(period, now: now);
    if (centerId != null && centerId.isNotEmpty) {
      await _validateCenter(auth.enterpriseId, centerId);
    }

    final result = await _db.execute(
      Sql.named('''
        SELECT b.bay_id,
               b.label,
               b.center_id,
               COALESCE(
                 SUM(
                   EXTRACT(
                     EPOCH FROM (
                       j.completed_at - COALESCE(j.started_at, j.created_at)
                     )
                   ) / 60.0
                 ),
                 0
               ) AS occupied_minutes
        FROM bays b
        LEFT JOIN jobs j
          ON j.bay_id = b.bay_id
         AND j.enterprise_id = @enterpriseId
         AND j.status = 'Completed'
         AND j.completed_at >= @periodStart
         AND j.completed_at < @periodEnd
        WHERE b.enterprise_id = @enterpriseId
          AND b.is_active = TRUE
          AND (
            @centerId::text IS NULL
            OR b.center_id = @centerId
          )
        GROUP BY b.bay_id, b.label, b.center_id
        ORDER BY b.label
      '''),
      parameters: {
        'enterpriseId': auth.enterpriseId,
        'periodStart': window.periodStart,
        'periodEnd': window.periodEnd,
        'centerId': _nullableParam(centerId),
      },
    );

    final availableMinutes = window.availableMinutes.toDouble();
    final bays = result.map((row) {
      final data = row.toColumnMap();
      final occupiedMinutes = _parseNum(data['occupied_minutes']).toDouble();
      final utilization = occupiedMinutes / availableMinutes;

      return {
        'bayId': data['bay_id'],
        'label': data['label'],
        'centerId': data['center_id'],
        'occupiedMinutes': occupiedMinutes,
        'availableMinutes': availableMinutes,
        'utilization': utilization,
      };
    }).toList();

    return {
      'centerId': centerId,
      'period': window.label,
      'periodStart': _formatTimestamp(window.periodStart),
      'periodEnd': _formatTimestamp(window.periodEnd),
      'bays': bays,
    };
  }

  Future<Map<String, dynamic>> getUserPerformance({
    required AuthContext auth,
    required String period,
    String? centerId,
    DateTime? now,
  }) async {
    final window = resolvePeriod(period, now: now);
    if (centerId != null && centerId.isNotEmpty) {
      await _validateCenter(auth.enterpriseId, centerId);
    }

    final result = await _db.execute(
      Sql.named('''
        SELECT u.user_id,
               u.display_name,
               COUNT(j.job_id) FILTER (
                 WHERE j.job_id IS NOT NULL
               )::int AS jobs_completed,
               COALESCE(
                 SUM(j.price) FILTER (WHERE j.job_id IS NOT NULL),
                 0
               ) AS revenue_handled
        FROM users u
        LEFT JOIN jobs j
          ON j.technician_id = u.user_id
         AND j.enterprise_id = @enterpriseId
         AND j.status = 'Completed'
         AND j.completed_at >= @periodStart
         AND j.completed_at < @periodEnd
         AND (
           @centerId::text IS NULL
           OR j.center_id = @centerId
         )
        WHERE u.enterprise_id = @enterpriseId
          AND u.is_active = TRUE
          AND u.role IN ('TECHNICIAN', 'SUPERVISOR')
          AND (
            @centerId::text IS NULL
            OR u.center_id = @centerId
            OR u.center_id IS NULL
          )
        GROUP BY u.user_id, u.display_name
        HAVING COUNT(j.job_id) FILTER (WHERE j.job_id IS NOT NULL) > 0
        ORDER BY jobs_completed DESC, u.display_name
      '''),
      parameters: {
        'enterpriseId': auth.enterpriseId,
        'periodStart': window.periodStart,
        'periodEnd': window.periodEnd,
        'centerId': _nullableParam(centerId),
      },
    );

    final users = result.map((row) {
      final data = row.toColumnMap();
      return {
        'userId': data['user_id'],
        'displayName': data['display_name'],
        'jobsCompleted': data['jobs_completed'] as int,
        'revenueHandled': _parseNum(data['revenue_handled']),
      };
    }).toList();

    return {
      'centerId': centerId,
      'period': window.label,
      'periodStart': _formatTimestamp(window.periodStart),
      'periodEnd': _formatTimestamp(window.periodEnd),
      'users': users,
    };
  }

  Future<void> _validateCenter(String enterpriseId, String centerId) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT center_id
        FROM centers
        WHERE center_id = @centerId
          AND enterprise_id = @enterpriseId
        LIMIT 1
      '''),
      parameters: {
        'centerId': centerId,
        'enterpriseId': enterpriseId,
      },
    );

    if (result.isEmpty) {
      throw AnalyticsValidationException(
        'centerId does not belong to this enterprise.',
      );
    }
  }

  String? _nullableParam(String? value) {
    if (value == null || value.isEmpty) {
      return null;
    }
    return value;
  }

  num _parseNum(dynamic value) {
    if (value is num) {
      return value;
    }
    return num.parse(value.toString());
  }

  String _formatTimestamp(DateTime value) {
    return value.toUtc().toIso8601String();
  }
}

class AnalyticsValidationException implements Exception {
  AnalyticsValidationException(this.message);

  final String message;
}
