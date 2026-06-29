/** @typedef {import('@aws-sdk/client-athena').AthenaClient} AthenaClient */

function esc(value) {
  return String(value).replace(/'/g, "''");
}

function ts(iso) {
  return iso.replace('T', ' ').replace('Z', '');
}

function dateOnly(iso) {
  return iso.slice(0, 10);
}

function whereClause({
  alias = 'j',
  enterpriseId,
  fromIso,
  toIso,
  centerIds,
  bayIds,
  vehicleTypes,
  jobTypes,
}) {
  const parts = [
    `${alias}.enterprise_id = '${esc(enterpriseId)}'`,
    `${alias}.status = 'Completed'`,
    `from_iso8601_timestamp(${alias}.completed_at) >= TIMESTAMP '${ts(fromIso)}'`,
    `from_iso8601_timestamp(${alias}.completed_at) < TIMESTAMP '${ts(toIso)}'`,
    `${alias}.dt >= '${dateOnly(fromIso)}'`,
    `${alias}.dt <= '${dateOnly(toIso)}'`,
  ];
  if (centerIds?.length) {
    parts.push(
      `${alias}.center_id IN (${centerIds.map((id) => `'${esc(id)}'`).join(', ')})`,
    );
  }
  if (bayIds?.length) {
    parts.push(
      `${alias}.bay_id IN (${bayIds.map((id) => `'${esc(id)}'`).join(', ')})`,
    );
  }
  if (vehicleTypes?.length) {
    parts.push(
      `${alias}.vehicle_type IN (${vehicleTypes.map((v) => `'${esc(v)}'`).join(', ')})`,
    );
  }
  if (jobTypes?.length) {
    parts.push(
      `${alias}.job_type IN (${jobTypes.map((v) => `'${esc(v)}'`).join(', ')})`,
    );
  }
  return parts.join('\n        AND ');
}

function cardsQuery(opts) {
  const w = whereClause(opts);
  const t = opts.table;
  return `
      SELECT
        COUNT(*) AS wash_count,
        COALESCE(SUM(COALESCE(CAST(j.amount_paid AS DOUBLE), CAST(j.price AS DOUBLE))), 0) AS revenue,
        COALESCE(AVG(
          CASE
            WHEN j.started_at IS NOT NULL THEN date_diff(
              'minute',
              from_iso8601_timestamp(j.created_at),
              from_iso8601_timestamp(j.started_at)
            )
          END
        ), 0) AS avg_queue_wait_minutes
      FROM ${t} j
      WHERE ${w}
    `;
}

function revenueByDimensionQuery(opts, dimension) {
  const column = dimension === 'vehicle_type' ? 'j.vehicle_type' : 'j.job_type';
  const w = whereClause(opts);
  return `
      SELECT COALESCE(${column}, 'Unknown') AS label,
             COALESCE(SUM(COALESCE(CAST(j.amount_paid AS DOUBLE), CAST(j.price AS DOUBLE))), 0) AS revenue
      FROM ${opts.table} j
      WHERE ${w}
      GROUP BY 1
      ORDER BY revenue DESC
    `;
}

function outletTableQuery(opts) {
  const w = whereClause(opts);
  return `
      SELECT j.center_id,
             COUNT(*) AS wash_count,
             COALESCE(SUM(COALESCE(CAST(j.amount_paid AS DOUBLE), CAST(j.price AS DOUBLE))), 0) AS revenue
      FROM ${opts.table} j
      WHERE ${w}
      GROUP BY j.center_id
      ORDER BY revenue DESC
    `;
}

function revenueTrendQuery(opts) {
  const w = whereClause(opts);
  return `
      SELECT date_trunc('week', from_iso8601_timestamp(j.completed_at)) AS week_start,
             COALESCE(SUM(COALESCE(CAST(j.amount_paid AS DOUBLE), CAST(j.price AS DOUBLE))), 0) AS revenue,
             COUNT(*) AS wash_count
      FROM ${opts.table} j
      WHERE ${w}
      GROUP BY 1
      ORDER BY 1
    `;
}

function peakHourQuery(opts) {
  const w = whereClause(opts);
  return `
      SELECT hour(from_iso8601_timestamp(j.completed_at)) AS hour,
             COUNT(*) AS wash_count
      FROM ${opts.table} j
      WHERE ${w}
      GROUP BY 1
      ORDER BY 1
    `;
}

function weekdayQuery(opts) {
  const w = whereClause(opts);
  return `
      SELECT day_of_week(from_iso8601_timestamp(j.completed_at)) AS dow,
             COUNT(*) AS wash_count
      FROM ${opts.table} j
      WHERE ${w}
      GROUP BY 1
      ORDER BY 1
    `;
}

function datasetProbeQuery(table, enterpriseId) {
  return `
    SELECT 1 AS ok
    FROM ${table} j
    WHERE j.enterprise_id = '${esc(enterpriseId)}'
    LIMIT 1
  `;
}

function dailySummaryByCenterQuery(opts) {
  const w = whereClause({ ...opts, bayIds: [], vehicleTypes: [], jobTypes: [] });
  const t = opts.table;
  return `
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
      FROM ${t} j
      WHERE ${w}
      GROUP BY j.center_id
      ORDER BY j.center_id
    `;
}

function dailySummaryByJobTypeQuery(opts) {
  const w = whereClause({ ...opts, bayIds: [], vehicleTypes: [], jobTypes: [] });
  const t = opts.table;
  return `
      SELECT j.center_id,
             COALESCE(j.job_type, 'Unknown') AS job_type,
             COUNT(*) AS vehicle_count
      FROM ${t} j
      WHERE ${w}
      GROUP BY j.center_id, COALESCE(j.job_type, 'Unknown')
      ORDER BY j.center_id, vehicle_count DESC
    `;
}

module.exports = {
  cardsQuery,
  revenueByDimensionQuery,
  outletTableQuery,
  revenueTrendQuery,
  peakHourQuery,
  weekdayQuery,
  datasetProbeQuery,
  dailySummaryByCenterQuery,
  dailySummaryByJobTypeQuery,
};
