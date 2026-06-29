import 'package:postgres/postgres.dart';

import '../db/database.dart';
import 'analytics_athena_sql.dart';
import 'analytics_query_backend.dart';
import 'analytics_query_models.dart';
import 'athena_query_executor.dart';

/// Production analytics: all job metrics from Athena (S3 export), metadata from Postgres.
class AthenaAnalyticsQueryBackend implements AnalyticsQueryBackend {
  AthenaAnalyticsQueryBackend(
    this._connections, {
    AthenaQueryExecutor? executor,
    AnalyticsAthenaSql? sql,
  })  : _executor = executor ?? AthenaQueryExecutor(),
        _sql = sql ?? AnalyticsAthenaSql();

  final ConnectionHolder _connections;
  final AthenaQueryExecutor _executor;
  final AnalyticsAthenaSql _sql;

  Connection get _db => _connections.connection;

  @override
  bool get isConfigured => AthenaQueryExecutor.isConfigured;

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
    if (!isConfigured) {
      throw AnalyticsBackendNotConfiguredException();
    }

    try {
      await _executor.execute(_sql.datasetProbeQuery(enterpriseId));
    } on AthenaQueryException {
      throw AnalyticsBackendNotConfiguredException();
    }

    final comparison = resolveComparisonWindow(request);
    final fromIso = request.dateFrom.toUtc().toIso8601String();
    final toIso = request.dateTo.toUtc().toIso8601String();

    final cards = await _buildCards(
      enterpriseId: enterpriseId,
      fromIso: fromIso,
      toIso: toIso,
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
        fromIso: comparison.dateFrom.toUtc().toIso8601String(),
        toIso: comparison.dateTo.toUtc().toIso8601String(),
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
            fromIso: fromIso,
            toIso: toIso,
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
            fromIso: fromIso,
            toIso: toIso,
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
            fromIso: fromIso,
            toIso: toIso,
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
            fromIso: fromIso,
            toIso: toIso,
            centerIds: centerIds,
            bayIds: bayIds,
            vehicleTypes: vehicleTypes,
            jobTypes: jobTypes,
            centerNames: centerNames,
            includeOperations: includeOperations,
          )
        : <Map<String, dynamic>>[];

    final trendTo = DateTime.now().toUtc();
    final trendFrom = trendTo.subtract(const Duration(days: 183));

    final revenueTrend = includeFinancial
        ? await _revenueTrend(
            enterpriseId: enterpriseId,
            fromIso: trendFrom.toUtc().toIso8601String(),
            toIso: trendTo.toUtc().toIso8601String(),
            centerIds: centerIds,
            bayIds: bayIds,
            vehicleTypes: vehicleTypes,
            jobTypes: jobTypes,
          )
        : <Map<String, dynamic>>[];

    final peakHours = includeOperations
        ? await _hourlyDistribution(
            enterpriseId: enterpriseId,
            fromIso: fromIso,
            toIso: toIso,
            centerIds: centerIds,
            bayIds: bayIds,
            vehicleTypes: vehicleTypes,
            jobTypes: jobTypes,
          )
        : <Map<String, dynamic>>[];

    final weekdayDistribution = includeOperations
        ? await _weekdayDistribution(
            enterpriseId: enterpriseId,
            fromIso: fromIso,
            toIso: toIso,
            centerIds: centerIds,
            bayIds: bayIds,
            vehicleTypes: vehicleTypes,
            jobTypes: jobTypes,
          )
        : <Map<String, dynamic>>[];

    return {
      'dateFrom': fromIso,
      'dateTo': toIso,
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
    if (!isConfigured) {
      throw AnalyticsBackendNotConfiguredException();
    }

    final fromIso = dayStart.toUtc().toIso8601String();
    final toIso = dayEnd.toUtc().toIso8601String();

    final metricsRows = await _executor.execute(
      _sql.dailySummaryByCenterQuery(
        enterpriseId: enterpriseId,
        fromIso: fromIso,
        toIso: toIso,
        centerIds: centerIds,
      ),
    );
    final jobTypeRows = await _executor.execute(
      _sql.dailySummaryByJobTypeQuery(
        enterpriseId: enterpriseId,
        fromIso: fromIso,
        toIso: toIso,
        centerIds: centerIds,
      ),
    );

    final jobTypesByCenter = <String, List<Map<String, dynamic>>>{};
    for (final row in jobTypeRows) {
      final centerId = row['center_id'] ?? '';
      jobTypesByCenter.putIfAbsent(centerId, () => []).add({
        'jobType': row['job_type'] ?? 'Unknown',
        'vehicleCount': _int(row['vehicle_count']),
      });
    }

    final scopedCenters = centerIds.isEmpty ? centerNames.keys.toList() : centerIds;
    final metricsByCenter = {
      for (final row in metricsRows) row['center_id'] ?? '': row,
    };

    final outlets = <Map<String, dynamic>>[];
    for (final centerId in scopedCenters) {
      final data = metricsByCenter[centerId];
      outlets.add({
        'centerId': centerId,
        'name': centerNames[centerId] ?? centerId,
        if (includeFinancial) ...{
          'totalCollected': data == null ? 0 : _num(data['total_collected']),
          'cashCollected': data == null ? 0 : _num(data['cash_collected']),
          'upiCollected': data == null ? 0 : _num(data['upi_collected']),
        },
        if (includeOperations)
          'vehicleCount': data == null ? 0 : _int(data['vehicle_count']),
        if (includeOperations)
          'vehiclesByJobType': jobTypesByCenter[centerId] ?? const [],
      });
    }

    return {
      'date': '${dayStart.year.toString().padLeft(4, '0')}-'
          '${dayStart.month.toString().padLeft(2, '0')}-'
          '${dayStart.day.toString().padLeft(2, '0')}',
      'includeFinancial': includeFinancial,
      'includeOperations': includeOperations,
      'outlets': outlets,
      'asOf': DateTime.now().toUtc().toIso8601String(),
      'dataSource': 'athena',
    };
  }

  Future<Map<String, dynamic>> _buildCards({
    required String enterpriseId,
    required String fromIso,
    required String toIso,
    required List<String> centerIds,
    required List<String> bayIds,
    required List<String> vehicleTypes,
    required List<String> jobTypes,
    required bool includeFinancial,
    required bool includeOperations,
    required int activeBayCount,
  }) async {
    final rows = await _executor.execute(
      _sql.cardsQuery(
        enterpriseId: enterpriseId,
        fromIso: fromIso,
        toIso: toIso,
        centerIds: centerIds,
        bayIds: bayIds,
        vehicleTypes: vehicleTypes,
        jobTypes: jobTypes,
      ),
    );
    if (rows.isEmpty) {
      return _emptyCards(includeFinancial, includeOperations);
    }
    final row = rows.first;
    final washCount = _int(row['wash_count']);
    final revenue = _num(row['revenue']);
    final occupiedMinutes = _num(row['occupied_minutes']);
    final patronCount = _int(row['patron_count']);
    final repeatPatronCount = _int(row['repeat_patron_count']);
    final calendarDays = _calendarDays(fromIso, toIso);
    final availableMinutes = calendarDays * 12 * 60 * activeBayCount;

    return {
      'label': 'current',
      'washCount': includeOperations ? washCount : null,
      'revenue': includeFinancial ? revenue : null,
      'bayUtilization': includeOperations && availableMinutes > 0
          ? occupiedMinutes / availableMinutes
          : null,
      'avgQueueWaitMinutes':
          includeOperations ? _num(row['avg_queue_wait_minutes']) : null,
      'repeatPatronRate': includeOperations && patronCount > 0
          ? (repeatPatronCount / patronCount) * 100
          : null,
      'avgRevenuePerWash': includeFinancial && washCount > 0
          ? revenue / washCount
          : null,
    };
  }

  Map<String, dynamic> _emptyCards(bool financial, bool operations) => {
    'label': 'current',
    'washCount': operations ? 0 : null,
    'revenue': financial ? 0 : null,
    'bayUtilization': operations ? 0 : null,
    'avgQueueWaitMinutes': operations ? 0 : null,
    'repeatPatronRate': operations ? 0 : null,
    'avgRevenuePerWash': financial ? 0 : null,
  };

  Future<List<Map<String, dynamic>>> _revenueByDimension({
    required String enterpriseId,
    required String fromIso,
    required String toIso,
    required String dimension,
    required List<String> centerIds,
    required List<String> bayIds,
    required List<String> vehicleTypes,
    required List<String> jobTypes,
  }) async {
    final rows = await _executor.execute(
      _sql.revenueByDimensionQuery(
        enterpriseId: enterpriseId,
        fromIso: fromIso,
        toIso: toIso,
        dimension: dimension,
        centerIds: centerIds,
        bayIds: bayIds,
        vehicleTypes: vehicleTypes,
        jobTypes: jobTypes,
      ),
    );
    final total = rows.fold<double>(0, (sum, row) => sum + _num(row['revenue']));
    return rows
        .map((row) {
          final revenue = _num(row['revenue']);
          return {
            'label': row['label'] ?? 'Unknown',
            'revenue': revenue,
            'percentage': total > 0 ? (revenue / total) * 100 : 0,
          };
        })
        .toList();
  }

  Future<List<Map<String, dynamic>>> _utilizationSlices({
    required String enterpriseId,
    required String fromIso,
    required String toIso,
    required List<String> centerIds,
    required List<String> bayIds,
    required List<String> vehicleTypes,
    required List<String> jobTypes,
    required bool singleCenterScope,
    required Map<String, String> centerNames,
    required Map<String, String> bayLabels,
    required int activeBayCount,
  }) async {
    final calendarDays = _calendarDays(fromIso, toIso);
    const minutesPerDay = 12 * 60;

    final rows = await _executor.execute(
      singleCenterScope
          ? _sql.utilizationByBayQuery(
              enterpriseId: enterpriseId,
              fromIso: fromIso,
              toIso: toIso,
              centerIds: centerIds,
              bayIds: bayIds,
              vehicleTypes: vehicleTypes,
              jobTypes: jobTypes,
            )
          : _sql.utilizationByCenterQuery(
              enterpriseId: enterpriseId,
              fromIso: fromIso,
              toIso: toIso,
              centerIds: centerIds,
              bayIds: bayIds,
              vehicleTypes: vehicleTypes,
              jobTypes: jobTypes,
            ),
    );

    final total = rows.fold<double>(
      0,
      (sum, row) => sum + _num(row['occupied_minutes']),
    );

    if (singleCenterScope) {
      final bayCount = bayIds.isNotEmpty ? bayIds.length : activeBayCount;
      final available = calendarDays * minutesPerDay * (bayCount > 0 ? bayCount : 1);
      return rows
          .map((row) {
            final sliceId = row['slice_id'] ?? 'unassigned';
            final occupied = _num(row['occupied_minutes']);
            return {
              'id': sliceId,
              'label': bayLabels[sliceId] ?? sliceId,
              'utilization': available > 0 ? occupied / available : 0,
              'percentage': total > 0 ? (occupied / total) * 100 : 0,
            };
          })
          .toList();
    }

    final bayCountByCenter = await _bayCountByCenter(
      enterpriseId: enterpriseId,
      centerIds: centerIds.isEmpty ? centerNames.keys.toList() : centerIds,
      bayIds: bayIds,
    );

    return rows
        .map((row) {
          final sliceId = row['slice_id'] ?? 'unknown';
          final occupied = _num(row['occupied_minutes']);
          final bays = bayCountByCenter[sliceId] ?? 1;
          final available = calendarDays * minutesPerDay * bays;
          return {
            'id': sliceId,
            'label': centerNames[sliceId] ?? sliceId,
            'utilization': available > 0 ? occupied / available : 0,
            'percentage': total > 0 ? (occupied / total) * 100 : 0,
          };
        })
        .toList();
  }

  Future<List<Map<String, dynamic>>> _outletTable({
    required String enterpriseId,
    required String fromIso,
    required String toIso,
    required List<String> centerIds,
    required List<String> bayIds,
    required List<String> vehicleTypes,
    required List<String> jobTypes,
    required Map<String, String> centerNames,
    required bool includeOperations,
  }) async {
    final rows = await _executor.execute(
      _sql.outletTableQuery(
        enterpriseId: enterpriseId,
        fromIso: fromIso,
        toIso: toIso,
        centerIds: centerIds,
        bayIds: bayIds,
        vehicleTypes: vehicleTypes,
        jobTypes: jobTypes,
      ),
    );
    final calendarDays = _calendarDays(fromIso, toIso);
    const minutesPerDay = 12 * 60;
    final bayCountByCenter = await _bayCountByCenter(
      enterpriseId: enterpriseId,
      centerIds: centerIds.isEmpty ? centerNames.keys.toList() : centerIds,
      bayIds: bayIds,
    );

    return rows
        .map((row) {
          final centerId = row['center_id'] ?? 'unknown';
          final bays = bayCountByCenter[centerId] ?? 1;
          final available = calendarDays * minutesPerDay * bays;
          final occupied = _num(row['occupied_minutes']);
          return {
            'centerId': centerId,
            'name': centerNames[centerId] ?? centerId,
            'revenue': _num(row['revenue']),
            'washCount': _int(row['wash_count']),
            'bayUtilization': includeOperations && available > 0
                ? occupied / available
                : null,
          };
        })
        .toList();
  }

  Future<List<Map<String, dynamic>>> _revenueTrend({
    required String enterpriseId,
    required String fromIso,
    required String toIso,
    required List<String> centerIds,
    required List<String> bayIds,
    required List<String> vehicleTypes,
    required List<String> jobTypes,
  }) async {
    final rows = await _executor.execute(
      _sql.revenueTrendQuery(
        enterpriseId: enterpriseId,
        fromIso: fromIso,
        toIso: toIso,
        centerIds: centerIds,
        bayIds: bayIds,
        vehicleTypes: vehicleTypes,
        jobTypes: jobTypes,
      ),
    );

    return rows
        .map((row) {
          final weekStart = DateTime.parse(row['week_start']!).toUtc();
          return {
            'weekStart': weekStart.toIso8601String(),
            'revenue': _num(row['revenue']),
            'washCount': _int(row['wash_count']),
            'showMonthLabel': weekStart.day <= 7,
          };
        })
        .toList();
  }

  Future<List<Map<String, dynamic>>> _hourlyDistribution({
    required String enterpriseId,
    required String fromIso,
    required String toIso,
    required List<String> centerIds,
    required List<String> bayIds,
    required List<String> vehicleTypes,
    required List<String> jobTypes,
  }) async {
    final rows = await _executor.execute(
      _sql.peakHourQuery(
        enterpriseId: enterpriseId,
        fromIso: fromIso,
        toIso: toIso,
        centerIds: centerIds,
        bayIds: bayIds,
        vehicleTypes: vehicleTypes,
        jobTypes: jobTypes,
      ),
    );
    return rows
        .map(
          (row) => {
            'hour': _int(row['hour']),
            'washCount': _int(row['wash_count']),
          },
        )
        .toList();
  }

  Future<List<Map<String, dynamic>>> _weekdayDistribution({
    required String enterpriseId,
    required String fromIso,
    required String toIso,
    required List<String> centerIds,
    required List<String> bayIds,
    required List<String> vehicleTypes,
    required List<String> jobTypes,
  }) async {
    const dayNames = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    final rows = await _executor.execute(
      _sql.weekdayQuery(
        enterpriseId: enterpriseId,
        fromIso: fromIso,
        toIso: toIso,
        centerIds: centerIds,
        bayIds: bayIds,
        vehicleTypes: vehicleTypes,
        jobTypes: jobTypes,
      ),
    );
    return rows
        .map((row) {
          final dow = _int(row['dow']);
          final index = dow >= 1 && dow <= 7 ? dow - 1 : 0;
          return {
            'weekday': dayNames[index],
            'weekdayIndex': index,
            'washCount': _int(row['wash_count']),
          };
        })
        .toList();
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

  int _calendarDays(String fromIso, String toIso) {
    final from = DateTime.parse(fromIso).toUtc();
    final to = DateTime.parse(toIso).toUtc();
    final start = DateTime.utc(from.year, from.month, from.day);
    final end = DateTime.utc(to.year, to.month, to.day);
    return end.difference(start).inDays.clamp(1, 730);
  }

  num _num(String? value) {
    if (value == null || value.isEmpty) {
      return 0;
    }
    return num.parse(value);
  }

  int _int(String? value) => _num(value).toInt();
}
