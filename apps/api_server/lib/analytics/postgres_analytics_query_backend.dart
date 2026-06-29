import 'package:postgres/postgres.dart';

import '../db/database.dart';
import 'analytics_query_backend.dart';
import 'analytics_query_models.dart';

/// Postgres-backed analytics for unit/integration tests.
/// Production uses [AthenaAnalyticsQueryBackend].
class PostgresAnalyticsQueryBackend implements AnalyticsQueryBackend {
  PostgresAnalyticsQueryBackend(this._connections);

  final ConnectionHolder _connections;
  Connection get _db => _connections.connection;

  @override
  bool get isConfigured => true;

  @override
  Future<Map<String, dynamic>> query({
    required String enterpriseId,
    required AnalyticsQueryRequest request,
    required List<String> centerIds,
    required List<String> bayIds,
    required List<String> vehicleTypes,
    required List<String> jobTypes,
    required bool includeFinancial,
    required bool includeOperations,
    required int activeBayCount,
    required Map<String, String> centerNames,
    required Map<String, String> bayLabels,
    required bool singleCenterScope,
  }) async {
    final comparison = resolveComparisonWindow(request);
    final cards = await _buildCards(
      enterpriseId: enterpriseId,
      from: request.dateFrom,
      to: request.dateTo,
      centerIds: centerIds,
      bayIds: bayIds,
      vehicleTypes: vehicleTypes,
      jobTypes: jobTypes,
      includeFinancial: includeFinancial,
      includeOperations: includeOperations,
      activeBayCount: activeBayCount,
    );
    Map<String, dynamic>? comparisonCards;
    if (comparison != null) {
      comparisonCards = await _buildCards(
        enterpriseId: enterpriseId,
        from: comparison.dateFrom,
        to: comparison.dateTo,
        centerIds: centerIds,
        bayIds: bayIds,
        vehicleTypes: vehicleTypes,
        jobTypes: jobTypes,
        includeFinancial: includeFinancial,
        includeOperations: includeOperations,
        activeBayCount: activeBayCount,
      );
    }

    final revenueByVehicleType = includeFinancial
        ? await _revenueByDimension(
            enterpriseId: enterpriseId,
            from: request.dateFrom,
            to: request.dateTo,
            dimension: 'vehicle_type',
            centerIds: centerIds,
            bayIds: bayIds,
            vehicleTypes: vehicleTypes,
            jobTypes: jobTypes,
          )
        : <Map<String, dynamic>>[];

    final revenueByJobType = includeFinancial
        ? await _revenueByDimension(
            enterpriseId: enterpriseId,
            from: request.dateFrom,
            to: request.dateTo,
            dimension: 'job_type',
            centerIds: centerIds,
            bayIds: bayIds,
            vehicleTypes: vehicleTypes,
            jobTypes: jobTypes,
          )
        : <Map<String, dynamic>>[];

    final utilizationSlices = includeOperations
        ? await _utilizationSlices(
            enterpriseId: enterpriseId,
            from: request.dateFrom,
            to: request.dateTo,
            centerIds: centerIds,
            bayIds: bayIds,
            vehicleTypes: vehicleTypes,
            jobTypes: jobTypes,
            singleCenterScope: singleCenterScope,
            centerNames: centerNames,
            bayLabels: bayLabels,
            activeBayCount: activeBayCount,
          )
        : <Map<String, dynamic>>[];

    final outletTable = includeFinancial
        ? await _outletTable(
            enterpriseId: enterpriseId,
            from: request.dateFrom,
            to: request.dateTo,
            centerIds: centerIds,
            bayIds: bayIds,
            vehicleTypes: vehicleTypes,
            jobTypes: jobTypes,
            centerNames: centerNames,
            activeBayCount: activeBayCount,
            includeOperations: includeOperations,
          )
        : <Map<String, dynamic>>[];

    final revenueTrend = includeFinancial
        ? await _revenueTrend(
            enterpriseId: enterpriseId,
            centerIds: centerIds,
            bayIds: bayIds,
            vehicleTypes: vehicleTypes,
            jobTypes: jobTypes,
          )
        : <Map<String, dynamic>>[];

    final peakHours = includeOperations
        ? await _hourlyDistribution(
            enterpriseId: enterpriseId,
            from: request.dateFrom,
            to: request.dateTo,
            centerIds: centerIds,
            bayIds: bayIds,
            vehicleTypes: vehicleTypes,
            jobTypes: jobTypes,
          )
        : <Map<String, dynamic>>[];

    final weekdayDistribution = includeOperations
        ? await _weekdayDistribution(
            enterpriseId: enterpriseId,
            from: request.dateFrom,
            to: request.dateTo,
            centerIds: centerIds,
            bayIds: bayIds,
            vehicleTypes: vehicleTypes,
            jobTypes: jobTypes,
          )
        : <Map<String, dynamic>>[];

    return {
      'dateFrom': request.dateFrom.toUtc().toIso8601String(),
      'dateTo': request.dateTo.toUtc().toIso8601String(),
      'compareWith': request.compareWith,
      'includeFinancial': includeFinancial,
      'includeOperations': includeOperations,
      'singleCenterScope': singleCenterScope,
      'cards': _mergeCardDeltas(cards, comparisonCards),
      'pieCharts': {
        'revenueByVehicleType': revenueByVehicleType,
        'utilizationSlices': utilizationSlices,
        'revenueByJobType': revenueByJobType,
      },
      'outletTable': outletTable,
      'revenueTrend': revenueTrend,
      'peakHourDistribution': peakHours,
      'weekdayDistribution': weekdayDistribution,
    };
  }

  @override
  Future<Map<String, dynamic>> dailySummary({
    required String enterpriseId,
    required DateTime dayStart,
    required DateTime dayEnd,
    required List<String> centerIds,
    required bool includeFinancial,
    required bool includeOperations,
    required Map<String, String> centerNames,
  }) async {
    final filters = _jobFilters(
      enterpriseId: enterpriseId,
      from: dayStart,
      to: dayEnd,
      centerIds: centerIds,
      bayIds: const [],
      vehicleTypes: const [],
      jobTypes: const [],
    );

    final metrics = await _db.execute(
      Sql.named('''
        SELECT j.center_id,
               COUNT(*)::int AS vehicle_count,
               COALESCE(SUM(COALESCE(j.amount_paid, j.price)), 0)::float8 AS total_collected,
               COALESCE(SUM(
                 COALESCE(
                   j.cash_amount,
                   CASE
                     WHEN j.payment_method = 'Cash'
                       THEN COALESCE(j.amount_paid, j.price)
                     ELSE 0
                   END
                 )
               ), 0)::float8 AS cash_collected,
               COALESCE(SUM(
                 COALESCE(
                   j.upi_amount,
                   CASE
                     WHEN j.payment_method = 'UPI'
                       THEN COALESCE(j.amount_paid, j.price)
                     ELSE 0
                   END
                 )
               ), 0)::float8 AS upi_collected
        FROM jobs j
        WHERE ${filters.whereClause}
        GROUP BY j.center_id
        ORDER BY j.center_id
      '''),
      parameters: filters.parameters,
    );

    final jobTypes = await _db.execute(
      Sql.named('''
        SELECT j.center_id,
               COALESCE(j.job_type, 'Unknown') AS job_type,
               COUNT(*)::int AS vehicle_count
        FROM jobs j
        WHERE ${filters.whereClause}
        GROUP BY j.center_id, COALESCE(j.job_type, 'Unknown')
        ORDER BY j.center_id, vehicle_count DESC
      '''),
      parameters: filters.parameters,
    );

    final jobTypesByCenter = <String, List<Map<String, dynamic>>>{};
    for (final row in jobTypes) {
      final data = row.toColumnMap();
      final centerId = data['center_id'] as String;
      jobTypesByCenter.putIfAbsent(centerId, () => []).add({
        'jobType': data['job_type'],
        'vehicleCount': data['vehicle_count'] as int,
      });
    }

    final scopedCenters = centerIds.isEmpty ? centerNames.keys.toList() : centerIds;
    final metricsByCenter = {
      for (final row in metrics)
        row.toColumnMap()['center_id'] as String: row.toColumnMap(),
    };

    final outlets = <Map<String, dynamic>>[];
    for (final centerId in scopedCenters) {
      final data = metricsByCenter[centerId];
      outlets.add(_outletDailySummary(
        centerId: centerId,
        name: centerNames[centerId] ?? centerId,
        data: data,
        jobTypes: jobTypesByCenter[centerId] ?? const [],
        includeFinancial: includeFinancial,
        includeOperations: includeOperations,
      ));
    }

    return {
      'date': _formatDate(dayStart),
      'includeFinancial': includeFinancial,
      'includeOperations': includeOperations,
      'outlets': outlets,
      'asOf': DateTime.now().toUtc().toIso8601String(),
      'dataSource': 'live',
    };
  }

  Map<String, dynamic> _outletDailySummary({
    required String centerId,
    required String name,
    required Map<String, dynamic>? data,
    required List<Map<String, dynamic>> jobTypes,
    required bool includeFinancial,
    required bool includeOperations,
  }) {
    return {
      'centerId': centerId,
      'name': name,
      if (includeFinancial) ...{
        'totalCollected': data == null ? 0 : _num(data['total_collected']),
        'cashCollected': data == null ? 0 : _num(data['cash_collected']),
        'upiCollected': data == null ? 0 : _num(data['upi_collected']),
      },
      if (includeOperations)
        'vehicleCount': data == null ? 0 : data['vehicle_count'] as int,
      if (includeOperations) 'vehiclesByJobType': jobTypes,
    };
  }

  String _formatDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  List<Map<String, dynamic>> _mergeCardDeltas(
    Map<String, dynamic> current,
    Map<String, dynamic>? comparison,
  ) {
    if (comparison == null) {
      return [current];
    }
    return [
      current,
      {
        ...comparison,
        'label': 'comparison',
        'revenueDelta': _delta(current['revenue'], comparison['revenue']),
        'washCountDelta': _delta(current['washCount'], comparison['washCount']),
        'bayUtilizationDelta':
            _delta(current['bayUtilization'], comparison['bayUtilization']),
        'avgQueueWaitMinutesDelta': _delta(
          current['avgQueueWaitMinutes'],
          comparison['avgQueueWaitMinutes'],
        ),
        'repeatPatronRateDelta': _delta(
          current['repeatPatronRate'],
          comparison['repeatPatronRate'],
        ),
      },
    ];
  }

  num? _delta(dynamic current, dynamic previous) {
    if (current == null || previous == null) {
      return null;
    }
    final c = _num(current);
    final p = _num(previous);
    if (p == 0) {
      return c == 0 ? 0 : null;
    }
    return ((c - p) / p) * 100;
  }

  Future<Map<String, dynamic>> _buildCards({
    required String enterpriseId,
    required DateTime from,
    required DateTime to,
    required List<String> centerIds,
    required List<String> bayIds,
    required List<String> vehicleTypes,
    required List<String> jobTypes,
    required bool includeFinancial,
    required bool includeOperations,
    required int activeBayCount,
  }) async {
    final filters = _jobFilters(
      enterpriseId: enterpriseId,
      from: from,
      to: to,
      centerIds: centerIds,
      bayIds: bayIds,
      vehicleTypes: vehicleTypes,
      jobTypes: jobTypes,
    );

    final metrics = await _db.execute(
      Sql.named('''
        SELECT
          COUNT(*)::int AS wash_count,
          COALESCE(SUM(COALESCE(amount_paid, price)), 0)::float8 AS revenue,
          COALESCE(
            AVG(
              EXTRACT(EPOCH FROM (started_at - created_at)) / 60.0
            ) FILTER (WHERE started_at IS NOT NULL),
            0
          )::float8 AS avg_queue_wait_minutes,
          COUNT(DISTINCT patron_id) FILTER (WHERE patron_id IS NOT NULL)::int AS patron_count,
          COUNT(DISTINCT patron_id) FILTER (
            WHERE patron_id IS NOT NULL
              AND patron_id IN (
                SELECT j2.patron_id
                FROM jobs j2
                WHERE j2.enterprise_id = @enterpriseId
                  AND j2.status = 'Completed'
                  AND j2.patron_id IS NOT NULL
                  AND j2.completed_at >= @from
                  AND j2.completed_at < @to
                GROUP BY j2.patron_id
                HAVING COUNT(*) > 1
              )
          )::int AS repeat_patron_count,
          COALESCE(
            SUM(
              EXTRACT(EPOCH FROM (completed_at - COALESCE(started_at, created_at))) / 60.0
            ),
            0
          )::float8 AS occupied_minutes
        FROM jobs j
        WHERE ${filters.whereClause}
      '''),
      parameters: filters.parameters,
    );

    final row = metrics.first.toColumnMap();
    final calendarDays = _calendarDays(from, to);
    final availableMinutes = calendarDays * 12 * 60 * activeBayCount;
    final occupiedMinutes = _num(row['occupied_minutes']);
    final patronCount = row['patron_count'] as int;
    final repeatPatronCount = row['repeat_patron_count'] as int;

    return {
      'label': 'current',
      'washCount': includeOperations ? row['wash_count'] as int : null,
      'revenue': includeFinancial ? _num(row['revenue']) : null,
      'bayUtilization': includeOperations && availableMinutes > 0
          ? occupiedMinutes / availableMinutes
          : null,
      'avgQueueWaitMinutes':
          includeOperations ? _num(row['avg_queue_wait_minutes']) : null,
      'repeatPatronRate': includeOperations && patronCount > 0
          ? (repeatPatronCount / patronCount) * 100
          : null,
      'avgRevenuePerWash': includeFinancial && (row['wash_count'] as int) > 0
          ? _num(row['revenue']) / (row['wash_count'] as int)
          : null,
    };
  }

  Future<List<Map<String, dynamic>>> _revenueByDimension({
    required String enterpriseId,
    required DateTime from,
    required DateTime to,
    required String dimension,
    required List<String> centerIds,
    required List<String> bayIds,
    required List<String> vehicleTypes,
    required List<String> jobTypes,
  }) async {
    final filters = _jobFilters(
      enterpriseId: enterpriseId,
      from: from,
      to: to,
      centerIds: centerIds,
      bayIds: bayIds,
      vehicleTypes: vehicleTypes,
      jobTypes: jobTypes,
    );
    final column = dimension == 'vehicle_type' ? 'vehicle_type' : 'job_type';

    final result = await _db.execute(
      Sql.named('''
        SELECT COALESCE($column, 'Unknown') AS label,
               COALESCE(SUM(COALESCE(amount_paid, price)), 0)::float8 AS revenue
        FROM jobs j
        WHERE ${filters.whereClause}
        GROUP BY 1
        ORDER BY revenue DESC
      '''),
      parameters: filters.parameters,
    );

    final total = result.fold<double>(
      0,
      (sum, row) => sum + _num(row.toColumnMap()['revenue']),
    );

    return result.map((row) {
      final data = row.toColumnMap();
      final revenue = _num(data['revenue']);
      return {
        'label': data['label'],
        'revenue': revenue,
        'percentage': total > 0 ? (revenue / total) * 100 : 0,
      };
    }).toList();
  }

  Future<List<Map<String, dynamic>>> _utilizationSlices({
    required String enterpriseId,
    required DateTime from,
    required DateTime to,
    required List<String> centerIds,
    required List<String> bayIds,
    required List<String> vehicleTypes,
    required List<String> jobTypes,
    required bool singleCenterScope,
    required Map<String, String> centerNames,
    required Map<String, String> bayLabels,
    required int activeBayCount,
  }) async {
    final filters = _jobFilters(
      enterpriseId: enterpriseId,
      from: from,
      to: to,
      centerIds: centerIds,
      bayIds: bayIds,
      vehicleTypes: vehicleTypes,
      jobTypes: jobTypes,
    );
    final calendarDays = _calendarDays(from, to);
    final minutesPerDay = 12 * 60;

    if (singleCenterScope) {
      final result = await _db.execute(
        Sql.named('''
          SELECT COALESCE(j.bay_id, 'unassigned') AS slice_id,
                 COALESCE(
                   SUM(
                     EXTRACT(EPOCH FROM (j.completed_at - COALESCE(j.started_at, j.created_at))) / 60.0
                   ),
                   0
                 )::float8 AS occupied_minutes
          FROM jobs j
          WHERE ${filters.whereClause}
          GROUP BY 1
          ORDER BY occupied_minutes DESC
        '''),
        parameters: filters.parameters,
      );

      final bayCount = bayIds.isNotEmpty ? bayIds.length : activeBayCount;
      final available = calendarDays * minutesPerDay * (bayCount > 0 ? bayCount : 1);
      final total = result.fold<double>(
        0,
        (sum, row) => sum + _num(row.toColumnMap()['occupied_minutes']),
      );
      return result.map((row) {
        final data = row.toColumnMap();
        final sliceId = data['slice_id'] as String;
        final occupied = _num(data['occupied_minutes']);
        return {
          'id': sliceId,
          'label': bayLabels[sliceId] ?? sliceId,
          'utilization': available > 0 ? occupied / available : 0,
          'percentage': total > 0 ? (occupied / total) * 100 : 0,
        };
      }).toList();
    }

    final result = await _db.execute(
      Sql.named('''
        SELECT j.center_id AS slice_id,
               COALESCE(
                 SUM(
                   EXTRACT(EPOCH FROM (j.completed_at - COALESCE(j.started_at, j.created_at))) / 60.0
                 ),
                 0
               )::float8 AS occupied_minutes
        FROM jobs j
        WHERE ${filters.whereClause}
        GROUP BY j.center_id
        ORDER BY occupied_minutes DESC
      '''),
      parameters: filters.parameters,
    );

    final centersInScope = centerIds.isEmpty
        ? centerNames.keys.toList()
        : centerIds;
    final bayCountByCenter = await _bayCountByCenter(
      enterpriseId: enterpriseId,
      centerIds: centersInScope,
      bayIds: bayIds,
    );

    final total = result.fold<double>(
      0,
      (sum, row) => sum + _num(row.toColumnMap()['occupied_minutes']),
    );

    return result.map((row) {
      final data = row.toColumnMap();
      final sliceId = data['slice_id'] as String;
      final occupied = _num(data['occupied_minutes']);
      final bays = bayCountByCenter[sliceId] ?? 1;
      final available = calendarDays * minutesPerDay * bays;
      return {
        'id': sliceId,
        'label': centerNames[sliceId] ?? sliceId,
        'utilization': available > 0 ? occupied / available : 0,
        'percentage': total > 0 ? (occupied / total) * 100 : 0,
      };
    }).toList();
  }

  Future<Map<String, int>> _bayCountByCenter({
    required String enterpriseId,
    required List<String> centerIds,
    required List<String> bayIds,
  }) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT center_id, COUNT(*)::int AS bay_count
        FROM bays
        WHERE enterprise_id = @enterpriseId
          AND is_active = TRUE
          AND (
            cardinality(@centerIds::text[]) = 0
            OR center_id = ANY(@centerIds)
          )
          AND (
            cardinality(@bayIds::text[]) = 0
            OR bay_id = ANY(@bayIds)
          )
        GROUP BY center_id
      '''),
      parameters: {
        'enterpriseId': enterpriseId,
        'centerIds': centerIds,
        'bayIds': bayIds,
      },
    );

    return {
      for (final row in result)
        row.toColumnMap()['center_id'] as String: row.toColumnMap()['bay_count'] as int,
    };
  }

  Future<List<Map<String, dynamic>>> _outletTable({
    required String enterpriseId,
    required DateTime from,
    required DateTime to,
    required List<String> centerIds,
    required List<String> bayIds,
    required List<String> vehicleTypes,
    required List<String> jobTypes,
    required Map<String, String> centerNames,
    required int activeBayCount,
    required bool includeOperations,
  }) async {
    final filters = _jobFilters(
      enterpriseId: enterpriseId,
      from: from,
      to: to,
      centerIds: centerIds,
      bayIds: bayIds,
      vehicleTypes: vehicleTypes,
      jobTypes: jobTypes,
    );
    final calendarDays = _calendarDays(from, to);
    final minutesPerDay = 12 * 60;

    final result = await _db.execute(
      Sql.named('''
        SELECT j.center_id,
               COUNT(*)::int AS wash_count,
               COALESCE(SUM(COALESCE(amount_paid, price)), 0)::float8 AS revenue,
               COALESCE(
                 SUM(
                   EXTRACT(EPOCH FROM (j.completed_at - COALESCE(j.started_at, j.created_at))) / 60.0
                 ),
                 0
               )::float8 AS occupied_minutes
        FROM jobs j
        WHERE ${filters.whereClause}
        GROUP BY j.center_id
        ORDER BY revenue DESC
      '''),
      parameters: filters.parameters,
    );

    final bayCountByCenter = await _bayCountByCenter(
      enterpriseId: enterpriseId,
      centerIds: centerIds.isEmpty ? centerNames.keys.toList() : centerIds,
      bayIds: bayIds,
    );

    return result.map((row) {
      final data = row.toColumnMap();
      final centerId = data['center_id'] as String;
      final bays = bayCountByCenter[centerId] ?? 1;
      final available = calendarDays * minutesPerDay * bays;
      final occupied = _num(data['occupied_minutes']);
      return {
        'centerId': centerId,
        'name': centerNames[centerId] ?? centerId,
        'revenue': _num(data['revenue']),
        'washCount': data['wash_count'] as int,
        'bayUtilization': includeOperations && available > 0
            ? occupied / available
            : null,
      };
    }).toList();
  }

  Future<List<Map<String, dynamic>>> _revenueTrend({
    required String enterpriseId,
    required List<String> centerIds,
    required List<String> bayIds,
    required List<String> vehicleTypes,
    required List<String> jobTypes,
  }) async {
    final to = DateTime.now().toUtc();
    final from = to.subtract(const Duration(days: 183));
    final filters = _jobFilters(
      enterpriseId: enterpriseId,
      from: from,
      to: to,
      centerIds: centerIds,
      bayIds: bayIds,
      vehicleTypes: vehicleTypes,
      jobTypes: jobTypes,
    );

    final result = await _db.execute(
      Sql.named('''
        SELECT date_trunc('week', completed_at AT TIME ZONE 'UTC') AS week_start,
               COALESCE(SUM(COALESCE(amount_paid, price)), 0)::float8 AS revenue,
               COUNT(*)::int AS wash_count
        FROM jobs j
        WHERE ${filters.whereClause}
        GROUP BY 1
        ORDER BY 1
      '''),
      parameters: filters.parameters,
    );

    return result.map((row) {
      final data = row.toColumnMap();
      final weekStart = data['week_start'] as DateTime;
      return {
        'weekStart': weekStart.toUtc().toIso8601String(),
        'revenue': _num(data['revenue']),
        'washCount': data['wash_count'] as int,
        'showMonthLabel': weekStart.day <= 7,
      };
    }).toList();
  }

  Future<List<Map<String, dynamic>>> _hourlyDistribution({
    required String enterpriseId,
    required DateTime from,
    required DateTime to,
    required List<String> centerIds,
    required List<String> bayIds,
    required List<String> vehicleTypes,
    required List<String> jobTypes,
  }) async {
    final filters = _jobFilters(
      enterpriseId: enterpriseId,
      from: from,
      to: to,
      centerIds: centerIds,
      bayIds: bayIds,
      vehicleTypes: vehicleTypes,
      jobTypes: jobTypes,
    );

    final result = await _db.execute(
      Sql.named('''
        SELECT EXTRACT(HOUR FROM completed_at AT TIME ZONE 'UTC')::int AS hour,
               COUNT(*)::int AS wash_count
        FROM jobs j
        WHERE ${filters.whereClause}
        GROUP BY 1
        ORDER BY 1
      '''),
      parameters: filters.parameters,
    );

    return result
        .map(
          (row) => {
            'hour': row.toColumnMap()['hour'] as int,
            'washCount': row.toColumnMap()['wash_count'] as int,
          },
        )
        .toList();
  }

  Future<List<Map<String, dynamic>>> _weekdayDistribution({
    required String enterpriseId,
    required DateTime from,
    required DateTime to,
    required List<String> centerIds,
    required List<String> bayIds,
    required List<String> vehicleTypes,
    required List<String> jobTypes,
  }) async {
    final filters = _jobFilters(
      enterpriseId: enterpriseId,
      from: from,
      to: to,
      centerIds: centerIds,
      bayIds: bayIds,
      vehicleTypes: vehicleTypes,
      jobTypes: jobTypes,
    );

    const dayNames = [
      'Sunday',
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
    ];

    final result = await _db.execute(
      Sql.named('''
        SELECT EXTRACT(DOW FROM completed_at AT TIME ZONE 'UTC')::int AS dow,
               COUNT(*)::int AS wash_count
        FROM jobs j
        WHERE ${filters.whereClause}
        GROUP BY 1
        ORDER BY 1
      '''),
      parameters: filters.parameters,
    );

    return result
        .map(
          (row) {
            final dow = row.toColumnMap()['dow'] as int;
            return {
              'weekday': dayNames[dow],
              'weekdayIndex': dow,
              'washCount': row.toColumnMap()['wash_count'] as int,
            };
          },
        )
        .toList();
  }

  _JobFilters _jobFilters({
    required String enterpriseId,
    required DateTime from,
    required DateTime to,
    required List<String> centerIds,
    required List<String> bayIds,
    required List<String> vehicleTypes,
    required List<String> jobTypes,
  }) {
    return _JobFilters(
      whereClause: '''
        j.enterprise_id = @enterpriseId
        AND j.status = 'Completed'
        AND j.completed_at >= @from
        AND j.completed_at < @to
        AND (
          cardinality(@centerIds::text[]) = 0
          OR j.center_id = ANY(@centerIds)
        )
        AND (
          cardinality(@bayIds::text[]) = 0
          OR j.bay_id = ANY(@bayIds)
        )
        AND (
          cardinality(@vehicleTypes::text[]) = 0
          OR j.vehicle_type = ANY(@vehicleTypes)
        )
        AND (
          cardinality(@jobTypes::text[]) = 0
          OR j.job_type = ANY(@jobTypes)
        )
      ''',
      parameters: {
        'enterpriseId': enterpriseId,
        'from': from.toUtc(),
        'to': to.toUtc(),
        'centerIds': centerIds,
        'bayIds': bayIds,
        'vehicleTypes': vehicleTypes,
        'jobTypes': jobTypes,
      },
    );
  }

  int _calendarDays(DateTime from, DateTime to) {
    final start = DateTime.utc(from.year, from.month, from.day);
    final end = DateTime.utc(to.year, to.month, to.day);
    return end.difference(start).inDays.clamp(1, 730);
  }

  num _num(dynamic value) {
    if (value is num) {
      return value;
    }
    return num.parse(value.toString());
  }
}

class _JobFilters {
  _JobFilters({required this.whereClause, required this.parameters});

  final String whereClause;
  final Map<String, dynamic> parameters;
}
