const {
  AthenaClient,
  StartQueryExecutionCommand,
  GetQueryExecutionCommand,
  GetQueryResultsCommand,
} = require('@aws-sdk/client-athena');
const { S3Client, ListObjectsV2Command } = require('@aws-sdk/client-s3');
const { getCached, getStaleCached, putCache } = require('../shared/cache');
const { reserveSyncQuota, releaseSyncQuota } = require('../shared/syncQuota');
const { HttpError } = require('../shared/http');
const { getEnterpriseMeta } = require('../shared/auth');
const { listCentersWithBays } = require('./enterpriseService');
const {
  readLiveDailySummary,
  isTodayUtc,
} = require('./dailySummaryRollup');
const {
  cardsQuery,
  revenueByDimensionQuery,
  outletTableQuery,
  revenueTrendQuery,
  peakHourQuery,
  weekdayQuery,
  datasetProbeQuery,
} = require('./analyticsSql');

const athena = new AthenaClient({});
const s3 = new S3Client({});

function tableName() {
  return process.env.GLUE_JOBS_TABLE || 'carwash_jobs';
}

function databaseName() {
  return process.env.GLUE_DATABASE_NAME;
}

function workgroup() {
  return process.env.ATHENA_WORKGROUP_NAME;
}

/** Athena timestamps use a space separator; Flutter expects ISO-8601. */
function athenaTimestampToIso(value) {
  if (value == null || value === '') {
    return new Date(0).toISOString();
  }
  const text = String(value).trim();
  if (text.includes('T')) {
    const parsed = new Date(text.replace(/ UTC$/, 'Z'));
    return Number.isNaN(parsed.getTime()) ? text : parsed.toISOString();
  }
  const parsed = new Date(`${text.replace(/ UTC$/, '').replace(' ', 'T')}Z`);
  return Number.isNaN(parsed.getTime()) ? text : parsed.toISOString();
}

function athenaFailureMessage(status) {
  return (
    status?.QueryExecution?.Status?.StateChangeReason ||
    status?.QueryExecution?.Status?.AthenaError?.ErrorMessage ||
    'Analytics query failed'
  );
}

async function runAthenaQuery(sql) {
  let id;
  try {
    const start = await athena.send(
      new StartQueryExecutionCommand({
        QueryString: sql,
        QueryExecutionContext: { Database: databaseName() },
        WorkGroup: workgroup(),
      }),
    );
    id = start.QueryExecutionId;
  } catch (error) {
    console.error('Athena StartQueryExecution failed', error);
    throw new HttpError(503, error.message || 'Analytics query failed to start');
  }

  let state = 'RUNNING';
  // Lambda timeout is 29s — keep polling within API budget.
  for (let i = 0; i < 50; i++) {
    await new Promise((r) => setTimeout(r, 400));
    let status;
    try {
      status = await athena.send(
        new GetQueryExecutionCommand({ QueryExecutionId: id }),
      );
    } catch (error) {
      console.error('Athena GetQueryExecution failed', error);
      throw new HttpError(503, error.message || 'Analytics query status failed');
    }
    state = status.QueryExecution?.Status?.State;
    if (state === 'SUCCEEDED') break;
    if (state === 'FAILED' || state === 'CANCELLED') {
      const message = athenaFailureMessage(status);
      console.error('Athena query failed', message);
      throw new HttpError(503, message);
    }
  }
  if (state !== 'SUCCEEDED') {
    throw new HttpError(503, 'Analytics query timed out');
  }

  try {
    const results = await athena.send(
      new GetQueryResultsCommand({ QueryExecutionId: id }),
    );
    const rows = results.ResultSet?.Rows ?? [];
    if (rows.length <= 1) return [];
    const headers = rows[0].Data.map((c) => c.VarCharValue);
    return rows.slice(1).map((row) => {
      const obj = {};
      row.Data.forEach((cell, idx) => {
        obj[headers[idx]] = cell.VarCharValue ?? null;
      });
      return obj;
    });
  } catch (error) {
    console.error('Athena GetQueryResults failed', error);
    throw new HttpError(503, error.message || 'Analytics query results failed');
  }
}

async function hasExportData(enterpriseId) {
  const prefix = `${process.env.ANALYTICS_PREFIX || 'analytics'}/scope_id=${enterpriseId}/jobs/`;
  const result = await s3.send(
    new ListObjectsV2Command({
      Bucket: process.env.ANALYTICS_BUCKET_NAME,
      Prefix: prefix,
      MaxKeys: 1,
    }),
  );
  return (result.Contents?.length ?? 0) > 0;
}

function pctSlices(rows, valueKey, idKey = 'label') {
  const total = rows.reduce((s, r) => s + Number(r[valueKey] || 0), 0);
  return rows.map((r) => ({
    id: r[idKey] || r.slice_id || r.label,
    label: r.label || r.slice_id || r.center_id || 'Unknown',
    revenue: Number(r.revenue || 0),
    utilization: Number(r.utilization || 0),
    percentage: total > 0 ? (Number(r[valueKey] || 0) / total) * 100 : 0,
  }));
}

function resolveSummaryAccess(auth, meta) {
  if (auth.role === 'OWNER') return true;
  if (auth.role === 'SUPERVISOR') {
    return meta?.supervisorAnalyticsEnabled !== false && !!auth.centerId;
  }
  return false;
}

async function analyticsStatus(enterpriseId, auth) {
  const meta = await getEnterpriseMeta(enterpriseId);
  let ready = false;
  try {
    if (await hasExportData(enterpriseId)) {
      ready = true;
    } else {
      const rows = await runAthenaQuery(
        datasetProbeQuery(tableName(), enterpriseId),
      );
      ready = rows.length > 0;
    }
  } catch {
    ready = false;
  }
  const summaryReady = resolveSummaryAccess(auth, meta);
  const includeFinancial =
    auth.role === 'OWNER' ||
    (auth.role === 'SUPERVISOR' && meta?.supervisorFinancialAccessEnabled);
  return {
    ready,
    summaryReady,
    athenaEnabled: true,
    capabilities: {
      summary: summaryReady,
      operations: ready && summaryReady,
      financial: ready && includeFinancial,
    },
    analyticsSettings: {
      supervisorAnalyticsEnabled: meta?.supervisorAnalyticsEnabled !== false,
      supervisorFinancialAccessEnabled:
        meta?.supervisorFinancialAccessEnabled === true,
    },
  };
}

function validateQueryBody(body) {
  if (!body.dateFrom || !body.dateTo) {
    throw new HttpError(400, 'dateFrom and dateTo are required');
  }
  const from = new Date(body.dateFrom);
  const to = new Date(body.dateTo);
  if (!(to > from)) throw new HttpError(400, 'dateTo must be after dateFrom');
  const days = (to - from) / 86400000;
  if (days > 730) throw new HttpError(400, 'Date range cannot exceed 730 days');
  if (
    body.compareWith &&
    !['previous_period', 'year_ago'].includes(body.compareWith)
  ) {
    throw new HttpError(400, 'Invalid compareWith');
  }
}

async function analyticsQuery(enterpriseId, auth, body) {
  validateQueryBody(body);
  const meta = await getEnterpriseMeta(enterpriseId);
  if (auth.role === 'SUPERVISOR') {
    if (meta?.supervisorAnalyticsEnabled === false) {
      throw new HttpError(403, 'Analytics not enabled for supervisors');
    }
    if (!auth.centerId) throw new HttpError(403, 'Supervisor has no center assignment');
    body.centerIds = [auth.centerId];
  }

  const cachePayload = { ...body, role: auth.role };
  const cached = await getCached(enterpriseId, 'analytics-query', cachePayload);
  if (cached) {
    return {
      data: cached.data,
      headers: {
        'X-Cache': 'HIT',
        'X-Cache-Expires-At': cached.expiresAt,
      },
    };
  }

  const quota = await reserveSyncQuota(
    enterpriseId,
    auth.userId,
    auth.role,
  );
  if (!quota.allowed) {
    const stale = await getStaleCached(
      enterpriseId,
      'analytics-query',
      cachePayload,
    );
    if (stale) {
      return {
        data: stale.data,
        headers: {
          'X-Cache': 'STALE',
          'X-Cache-Expires-At': stale.expiresAt ?? '',
          'X-Sync-Quota-Exceeded': 'true',
        },
      };
    }
    throw new HttpError(429, 'Daily sync limit reached', {
      code: 'SYNC_QUOTA_EXCEEDED',
      limit: quota.limit,
      resetsAt: quota.resetsAt,
    });
  }

  const includeFinancial =
    auth.role === 'OWNER' ||
    (auth.role === 'SUPERVISOR' && meta?.supervisorFinancialAccessEnabled);

  const opts = {
    table: tableName(),
    enterpriseId,
    fromIso: new Date(body.dateFrom).toISOString(),
    toIso: new Date(body.dateTo).toISOString(),
    centerIds: body.centerIds || [],
    bayIds: body.bayIds || [],
    vehicleTypes: body.vehicleTypes || [],
    jobTypes: body.jobTypes || [],
  };

  const weekdayNames = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  try {
    const [
      cardsRows,
      vehicleRev,
      jobRev,
      outlets,
      trend,
      peak,
      weekday,
      centers,
    ] = await Promise.all([
      runAthenaQuery(cardsQuery(opts)),
      runAthenaQuery(revenueByDimensionQuery(opts, 'vehicle_type')),
      runAthenaQuery(revenueByDimensionQuery(opts, 'job_type')),
      runAthenaQuery(outletTableQuery(opts)),
      runAthenaQuery(revenueTrendQuery(opts)),
      runAthenaQuery(peakHourQuery(opts)),
      runAthenaQuery(weekdayQuery(opts)),
      listCentersWithBays(enterpriseId),
    ]);

    const card = cardsRows[0] || {};
    const cards = [
      {
        label: 'current',
        washCount: Number(card.wash_count || 0),
        ...(includeFinancial
          ? {
              revenue: Number(card.revenue || 0),
              avgRevenuePerWash:
                Number(card.wash_count) > 0
                  ? Number(card.revenue) / Number(card.wash_count)
                  : 0,
            }
          : {}),
        avgQueueWaitMinutes: Number(card.avg_queue_wait_minutes || 0),
      },
    ];

    const centerNames = Object.fromEntries(
      centers
        .filter((c) => c.centerId)
        .map((c) => [c.centerId, c.name || c.centerId]),
    );

    const data = {
      dateFrom: body.dateFrom,
      dateTo: body.dateTo,
      compareWith: body.compareWith ?? null,
      includeFinancial,
      includeOperations: true,
      singleCenterScope: (body.centerIds || []).length === 1,
      cards,
      pieCharts: {
        revenueByVehicleType: pctSlices(vehicleRev, 'revenue').map((s) => ({
          label: s.label,
          revenue: s.revenue,
          percentage: s.percentage,
        })),
        revenueByJobType: pctSlices(jobRev, 'revenue').map((s) => ({
          label: s.label,
          revenue: s.revenue,
          percentage: s.percentage,
        })),
        utilizationSlices: [],
      },
      outletTable: outlets.map((o) => ({
        centerId: o.center_id,
        name: centerNames[o.center_id] || o.center_id,
        revenue: includeFinancial ? Number(o.revenue || 0) : undefined,
        washCount: Number(o.wash_count || 0),
      })),
      revenueTrend: trend.map((t) => {
        const weekStartIso = athenaTimestampToIso(t.week_start);
        const weekStartDate = new Date(weekStartIso);
        return {
          weekStart: weekStartIso,
          revenue: includeFinancial ? Number(t.revenue || 0) : undefined,
          washCount: Number(t.wash_count || 0),
          showMonthLabel: weekStartDate.getUTCDate() <= 7,
        };
      }),
      peakHourDistribution: peak.map((p) => ({
        hour: Number(p.hour || 0),
        washCount: Number(p.wash_count || 0),
      })),
      weekdayDistribution: weekday.map((w) => {
        const dow = Number(w.dow || 1);
        const weekdayIndex = dow >= 1 && dow <= 7 ? dow - 1 : 0;
        return {
          weekdayIndex,
          weekday: weekdayNames[weekdayIndex] ?? 'Monday',
          washCount: Number(w.wash_count || 0),
        };
      }),
    };

    const { expiresAt } = await putCache(
      enterpriseId,
      'analytics-query',
      cachePayload,
      data,
    );

    return {
      data,
      headers: {
        'X-Cache': 'MISS',
        'X-Cache-Expires-At': expiresAt,
        'X-Sync-Remaining': String(quota.remaining),
      },
    };
  } catch (error) {
    await releaseSyncQuota(enterpriseId, auth.userId);
    throw error;
  }
}

function validateDailySummaryBody(body) {
  if (!body.date) {
    throw new HttpError(400, 'date is required');
  }
  const parsed = new Date(body.date);
  if (Number.isNaN(parsed.getTime())) {
    throw new HttpError(400, 'date must be a valid ISO date');
  }
}

async function analyticsDailySummary(enterpriseId, auth, body) {
  validateDailySummaryBody(body);
  const meta = await getEnterpriseMeta(enterpriseId);
  if (auth.role === 'SUPERVISOR') {
    if (meta?.supervisorAnalyticsEnabled === false) {
      throw new HttpError(403, 'Analytics not enabled for supervisors');
    }
    if (!auth.centerId) throw new HttpError(403, 'Supervisor has no center assignment');
    body.centerId = auth.centerId;
  }

  const forceRefresh = body.forceRefresh === true;
  const day = new Date(body.date);
  const dayStart = new Date(
    Date.UTC(day.getUTCFullYear(), day.getUTCMonth(), day.getUTCDate()),
  );
  const dateLabel = dayStart.toISOString().slice(0, 10);
  const isToday = isTodayUtc(dateLabel);

  const includeFinancial =
    auth.role === 'OWNER' ||
    (auth.role === 'SUPERVISOR' && meta?.supervisorFinancialAccessEnabled);
  const includeOperations = true;

  const centers = await listCentersWithBays(enterpriseId);
  const centerNames = Object.fromEntries(
    centers
      .filter((c) => c.centerId)
      .map((c) => [c.centerId, c.name || c.centerId]),
  );
  const centerIds = body.centerId ? [body.centerId] : [];
  const scopedCenters = centerIds.length ? centerIds : centers.map((c) => c.centerId);

  const cachePayload = { ...body, role: auth.role };
  if (!isToday && !forceRefresh) {
    const cached = await getCached(enterpriseId, 'analytics-daily-summary', cachePayload);
    if (cached) {
      return {
        data: cached.data,
        headers: {
          'X-Cache': 'HIT',
          'X-Cache-Expires-At': cached.expiresAt,
          'X-Data-Source': 'live',
        },
      };
    }
  }

  const data = await readLiveDailySummary({
    enterpriseId,
    date: dateLabel,
    scopedCenters,
    centerNames,
    includeFinancial,
    includeOperations,
    reconcile: forceRefresh || isToday,
  });

  if (!isToday) {
    const { expiresAt } = await putCache(
      enterpriseId,
      'analytics-daily-summary',
      cachePayload,
      data,
    );
    return {
      data,
      headers: {
        'X-Cache': forceRefresh ? 'RECONCILE' : 'MISS',
        'X-Cache-Expires-At': expiresAt,
        'X-Data-Source': 'live',
      },
    };
  }

  return {
    data,
    headers: {
      'X-Cache': forceRefresh ? 'RECONCILE' : 'LIVE',
      'X-Data-Source': 'live',
    },
  };
}

module.exports = { analyticsStatus, analyticsQuery, analyticsDailySummary };
