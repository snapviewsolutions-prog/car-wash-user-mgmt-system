import '../config/env.dart';

/// Builds Presto/Athena SQL against the exported [carwash_jobs] Glue table.
class AnalyticsAthenaSql {
  AnalyticsAthenaSql({String? table}) : _table = table ?? Env.athenaJobsTable;

  final String _table;

  String cardsQuery({
    required String enterpriseId,
    required String fromIso,
    required String toIso,
    required List<String> centerIds,
    required List<String> bayIds,
    required List<String> vehicleTypes,
    required List<String> jobTypes,
  }) {
    return '''
      SELECT
        COUNT(*) AS wash_count,
        COALESCE(SUM(COALESCE(CAST(amount_paid AS DOUBLE), CAST(price AS DOUBLE))), 0) AS revenue,
        COALESCE(AVG(
          CASE
            WHEN started_at IS NOT NULL THEN date_diff(
              'minute',
              from_iso8601_timestamp(created_at),
              from_iso8601_timestamp(started_at)
            )
          END
        ), 0) AS avg_queue_wait_minutes,
        COUNT(DISTINCT patron_id) FILTER (WHERE patron_id IS NOT NULL) AS patron_count,
        COUNT(DISTINCT CASE
          WHEN patron_id IS NOT NULL
            AND patron_id IN (
              SELECT j2.patron_id
              FROM $_table j2
              WHERE j2.scope_id = '${_esc(enterpriseId)}'
                AND j2.status = 'Completed'
                AND j2.patron_id IS NOT NULL
                AND from_iso8601_timestamp(j2.completed_at) >= TIMESTAMP '${_ts(fromIso)}'
                AND from_iso8601_timestamp(j2.completed_at) < TIMESTAMP '${_ts(toIso)}'
              GROUP BY j2.patron_id
              HAVING COUNT(*) > 1
            )
          THEN patron_id
        END) AS repeat_patron_count,
        COALESCE(SUM(date_diff('minute',
          from_iso8601_timestamp(COALESCE(started_at, created_at)),
          from_iso8601_timestamp(completed_at)
        )), 0) AS occupied_minutes
      FROM $_table j
      WHERE ${_where(
        enterpriseId: enterpriseId,
        fromIso: fromIso,
        toIso: toIso,
        centerIds: centerIds,
        bayIds: bayIds,
        vehicleTypes: vehicleTypes,
        jobTypes: jobTypes,
      )}
    ''';
  }

  String revenueByDimensionQuery({
    required String enterpriseId,
    required String fromIso,
    required String toIso,
    required String dimension,
    required List<String> centerIds,
    required List<String> bayIds,
    required List<String> vehicleTypes,
    required List<String> jobTypes,
  }) {
    final column = dimension == 'vehicle_type' ? 'vehicle_type' : 'job_type';
    return '''
      SELECT COALESCE($column, 'Unknown') AS label,
             COALESCE(SUM(COALESCE(CAST(amount_paid AS DOUBLE), CAST(price AS DOUBLE))), 0) AS revenue
      FROM $_table j
      WHERE ${_where(
        enterpriseId: enterpriseId,
        fromIso: fromIso,
        toIso: toIso,
        centerIds: centerIds,
        bayIds: bayIds,
        vehicleTypes: vehicleTypes,
        jobTypes: jobTypes,
      )}
      GROUP BY 1
      ORDER BY revenue DESC
    ''';
  }

  String utilizationByBayQuery({
    required String enterpriseId,
    required String fromIso,
    required String toIso,
    required List<String> centerIds,
    required List<String> bayIds,
    required List<String> vehicleTypes,
    required List<String> jobTypes,
  }) {
    return '''
      SELECT COALESCE(j.bay_id, 'unassigned') AS slice_id,
             COALESCE(SUM(date_diff('minute',
               from_iso8601_timestamp(COALESCE(started_at, created_at)),
               from_iso8601_timestamp(completed_at)
             )), 0) AS occupied_minutes
      FROM $_table j
      WHERE ${_where(
        enterpriseId: enterpriseId,
        fromIso: fromIso,
        toIso: toIso,
        centerIds: centerIds,
        bayIds: bayIds,
        vehicleTypes: vehicleTypes,
        jobTypes: jobTypes,
      )}
      GROUP BY 1
      ORDER BY occupied_minutes DESC
    ''';
  }

  String utilizationByCenterQuery({
    required String enterpriseId,
    required String fromIso,
    required String toIso,
    required List<String> centerIds,
    required List<String> bayIds,
    required List<String> vehicleTypes,
    required List<String> jobTypes,
  }) {
    return '''
      SELECT j.center_id AS slice_id,
             COALESCE(SUM(date_diff('minute',
               from_iso8601_timestamp(COALESCE(started_at, created_at)),
               from_iso8601_timestamp(completed_at)
             )), 0) AS occupied_minutes
      FROM $_table j
      WHERE ${_where(
        enterpriseId: enterpriseId,
        fromIso: fromIso,
        toIso: toIso,
        centerIds: centerIds,
        bayIds: bayIds,
        vehicleTypes: vehicleTypes,
        jobTypes: jobTypes,
      )}
      GROUP BY j.center_id
      ORDER BY occupied_minutes DESC
    ''';
  }

  String outletTableQuery({
    required String enterpriseId,
    required String fromIso,
    required String toIso,
    required List<String> centerIds,
    required List<String> bayIds,
    required List<String> vehicleTypes,
    required List<String> jobTypes,
  }) {
    return '''
      SELECT j.center_id,
             COUNT(*) AS wash_count,
             COALESCE(SUM(COALESCE(CAST(amount_paid AS DOUBLE), CAST(price AS DOUBLE))), 0) AS revenue,
             COALESCE(SUM(date_diff('minute',
               from_iso8601_timestamp(COALESCE(started_at, created_at)),
               from_iso8601_timestamp(completed_at)
             )), 0) AS occupied_minutes
      FROM $_table j
      WHERE ${_where(
        enterpriseId: enterpriseId,
        fromIso: fromIso,
        toIso: toIso,
        centerIds: centerIds,
        bayIds: bayIds,
        vehicleTypes: vehicleTypes,
        jobTypes: jobTypes,
      )}
      GROUP BY j.center_id
      ORDER BY revenue DESC
    ''';
  }

  String revenueTrendQuery({
    required String enterpriseId,
    required String fromIso,
    required String toIso,
    required List<String> centerIds,
    required List<String> bayIds,
    required List<String> vehicleTypes,
    required List<String> jobTypes,
  }) {
    return '''
      SELECT date_trunc('week', from_iso8601_timestamp(completed_at)) AS week_start,
             COALESCE(SUM(COALESCE(CAST(amount_paid AS DOUBLE), CAST(price AS DOUBLE))), 0) AS revenue,
             COUNT(*) AS wash_count
      FROM $_table j
      WHERE ${_where(
        enterpriseId: enterpriseId,
        fromIso: fromIso,
        toIso: toIso,
        centerIds: centerIds,
        bayIds: bayIds,
        vehicleTypes: vehicleTypes,
        jobTypes: jobTypes,
      )}
      GROUP BY 1
      ORDER BY 1
    ''';
  }

  String peakHourQuery({
    required String enterpriseId,
    required String fromIso,
    required String toIso,
    required List<String> centerIds,
    required List<String> bayIds,
    required List<String> vehicleTypes,
    required List<String> jobTypes,
  }) {
    return '''
      SELECT hour(from_iso8601_timestamp(completed_at)) AS hour,
             COUNT(*) AS wash_count
      FROM $_table j
      WHERE ${_where(
        enterpriseId: enterpriseId,
        fromIso: fromIso,
        toIso: toIso,
        centerIds: centerIds,
        bayIds: bayIds,
        vehicleTypes: vehicleTypes,
        jobTypes: jobTypes,
      )}
      GROUP BY 1
      ORDER BY 1
    ''';
  }

  String weekdayQuery({
    required String enterpriseId,
    required String fromIso,
    required String toIso,
    required List<String> centerIds,
    required List<String> bayIds,
    required List<String> vehicleTypes,
    required List<String> jobTypes,
  }) {
    return '''
      SELECT day_of_week(from_iso8601_timestamp(completed_at)) AS dow,
             COUNT(*) AS wash_count
      FROM $_table j
      WHERE ${_where(
        enterpriseId: enterpriseId,
        fromIso: fromIso,
        toIso: toIso,
        centerIds: centerIds,
        bayIds: bayIds,
        vehicleTypes: vehicleTypes,
        jobTypes: jobTypes,
      )}
      GROUP BY 1
      ORDER BY 1
    ''';
  }

  String datasetProbeQuery(String enterpriseId) => '''
    SELECT 1 AS ok
    FROM $_table
    WHERE scope_id = '${_esc(enterpriseId)}'
    LIMIT 1
  ''';

  String dailySummaryByCenterQuery({
    required String enterpriseId,
    required String fromIso,
    required String toIso,
    required List<String> centerIds,
  }) {
    return '''
      SELECT j.center_id,
             COUNT(*) AS vehicle_count,
             COALESCE(SUM(COALESCE(CAST(amount_paid AS DOUBLE), CAST(price AS DOUBLE))), 0) AS total_collected,
             COALESCE(SUM(
               COALESCE(
                 CAST(cash_amount AS DOUBLE),
                 CASE
                   WHEN payment_method = 'Cash'
                     THEN COALESCE(CAST(amount_paid AS DOUBLE), CAST(price AS DOUBLE))
                   ELSE 0
                 END
               )
             ), 0) AS cash_collected,
             COALESCE(SUM(
               COALESCE(
                 CAST(upi_amount AS DOUBLE),
                 CASE
                   WHEN payment_method = 'UPI'
                     THEN COALESCE(CAST(amount_paid AS DOUBLE), CAST(price AS DOUBLE))
                   ELSE 0
                 END
               )
             ), 0) AS upi_collected
      FROM $_table j
      WHERE ${_where(
        enterpriseId: enterpriseId,
        fromIso: fromIso,
        toIso: toIso,
        centerIds: centerIds,
        bayIds: const [],
        vehicleTypes: const [],
        jobTypes: const [],
      )}
      GROUP BY j.center_id
      ORDER BY j.center_id
    ''';
  }

  String dailySummaryByJobTypeQuery({
    required String enterpriseId,
    required String fromIso,
    required String toIso,
    required List<String> centerIds,
  }) {
    return '''
      SELECT j.center_id,
             COALESCE(j.job_type, 'Unknown') AS job_type,
             COUNT(*) AS vehicle_count
      FROM $_table j
      WHERE ${_where(
        enterpriseId: enterpriseId,
        fromIso: fromIso,
        toIso: toIso,
        centerIds: centerIds,
        bayIds: const [],
        vehicleTypes: const [],
        jobTypes: const [],
      )}
      GROUP BY j.center_id, COALESCE(j.job_type, 'Unknown')
      ORDER BY j.center_id, vehicle_count DESC
    ''';
  }

  String _where({
    required String enterpriseId,
    required String fromIso,
    required String toIso,
    required List<String> centerIds,
    required List<String> bayIds,
    required List<String> vehicleTypes,
    required List<String> jobTypes,
  }) {
    final parts = <String>[
      "j.scope_id = '${_esc(enterpriseId)}'",
      "j.status = 'Completed'",
      "from_iso8601_timestamp(j.completed_at) >= TIMESTAMP '${_ts(fromIso)}'",
      "from_iso8601_timestamp(j.completed_at) < TIMESTAMP '${_ts(toIso)}'",
      "j.dt >= '${_date(fromIso)}'",
      "j.dt <= '${_date(toIso)}'",
    ];
    if (centerIds.isNotEmpty) {
      parts.add(
        "j.center_id IN (${centerIds.map((id) => "'${_esc(id)}'").join(', ')})",
      );
    }
    if (bayIds.isNotEmpty) {
      parts.add(
        "j.bay_id IN (${bayIds.map((id) => "'${_esc(id)}'").join(', ')})",
      );
    }
    if (vehicleTypes.isNotEmpty) {
      parts.add(
        "j.vehicle_type IN (${vehicleTypes.map((v) => "'${_esc(v)}'").join(', ')})",
      );
    }
    if (jobTypes.isNotEmpty) {
      parts.add(
        "j.job_type IN (${jobTypes.map((v) => "'${_esc(v)}'").join(', ')})",
      );
    }
    return parts.join('\n        AND ');
  }

  String _esc(String value) => value.replaceAll("'", "''");

  String _ts(String iso) => iso.replaceAll('T', ' ').replaceAll('Z', '');

  String _date(String iso) => iso.substring(0, 10);
}
