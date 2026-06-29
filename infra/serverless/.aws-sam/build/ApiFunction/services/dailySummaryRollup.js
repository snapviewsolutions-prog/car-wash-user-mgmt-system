const {
  GetCommand,
  PutCommand,
  QueryCommand,
} = require('@aws-sdk/lib-dynamodb');
const { client, keys } = require('../shared/ddb');
const {
  businessDateLabel,
  businessDayBounds,
} = require('../shared/businessCalendar');

function summarySk(centerId, date) {
  return `SUMMARY#CENTER#${centerId}#DATE#${date}`;
}

function utcDateLabel(value) {
  return businessDateLabel(value);
}

function isTodayUtc(dateStr) {
  return dateStr === businessDateLabel(new Date());
}

function paymentSplits(job) {
  const total = Number(job.amountPaid ?? job.price ?? 0);
  let cash = 0;
  let upi = 0;
  if (job.paymentMethod === 'Cash') {
    cash = total;
  } else if (job.paymentMethod === 'UPI') {
    upi = total;
  } else if (job.paymentMethod === 'UPI+Cash') {
    cash = Number(job.cashAmount ?? 0);
    upi = Number(job.upiAmount ?? 0);
  } else {
    cash = Number(job.cashAmount ?? 0);
    upi = Number(job.upiAmount ?? 0);
  }
  return { total, cash, upi };
}

function formatOutlet(item, centerId, name, includeFinancial, includeOperations) {
  const jobTypeMap = item?.vehiclesByJobType ?? {};
  const vehiclesByJobType = Object.entries(jobTypeMap)
    .map(([jobType, vehicleCount]) => ({
      jobType,
      vehicleCount: Number(vehicleCount),
    }))
    .sort((a, b) => b.vehicleCount - a.vehicleCount);

  return {
    centerId,
    name: name || centerId,
    ...(includeFinancial
      ? {
          totalCollected: Number(item?.totalCollected ?? 0),
          cashCollected: Number(item?.cashCollected ?? 0),
          upiCollected: Number(item?.upiCollected ?? 0),
        }
      : {}),
    ...(includeOperations
      ? {
          vehicleCount: Number(item?.vehicleCount ?? 0),
          vehiclesByJobType,
        }
      : {}),
  };
}

async function queryCompletedJobsForCenter(enterpriseId, centerId) {
  const result = await client.send(
    new QueryCommand({
      TableName: process.env.OPS_TABLE_NAME,
      IndexName: 'Gsi1CenterJobs',
      KeyConditionExpression: 'gsi1pk = :pk',
      ExpressionAttributeValues: {
        ':pk': `ENT#${enterpriseId}#CENTER#${centerId}#STATUS#Completed`,
      },
    }),
  );
  return result.Items ?? [];
}

async function rebuildCenterSummary(enterpriseId, centerId, date) {
  const { dayStart, dayEnd } = businessDayBounds(date);
  const jobs = (await queryCompletedJobsForCenter(enterpriseId, centerId)).filter(
    (job) => {
      if (!job.completedAt) return false;
      const completed = new Date(job.completedAt);
      return completed >= dayStart && completed < dayEnd;
    },
  );

  let totalCollected = 0;
  let cashCollected = 0;
  let upiCollected = 0;
  const vehiclesByJobType = {};

  for (const job of jobs) {
    const { total, cash, upi } = paymentSplits(job);
    totalCollected += total;
    cashCollected += cash;
    upiCollected += upi;
    const jobType = job.jobType || 'Unknown';
    vehiclesByJobType[jobType] = (vehiclesByJobType[jobType] || 0) + 1;
  }

  const now = new Date().toISOString();
  const item = {
    ...keys(enterpriseId, summarySk(centerId, date)),
    entityType: 'dailySummary',
    centerId,
    date,
    totalCollected,
    cashCollected,
    upiCollected,
    vehicleCount: jobs.length,
    vehiclesByJobType,
    updatedAt: now,
  };

  await client.send(
    new PutCommand({ TableName: process.env.OPS_TABLE_NAME, Item: item }),
  );
  return item;
}

async function applyJobCompletion(enterpriseId, job) {
  if (!job.completedAt || !job.centerId) return;

  const date = utcDateLabel(job.completedAt);
  const { total, cash, upi } = paymentSplits(job);
  const jobType = job.jobType || 'Unknown';
  const now = new Date().toISOString();
  const key = keys(enterpriseId, summarySk(job.centerId, date));

  const existing = await client.send(
    new GetCommand({
      TableName: process.env.OPS_TABLE_NAME,
      Key: key,
    }),
  );

  const vehiclesByJobType = { ...(existing.Item?.vehiclesByJobType ?? {}) };
  vehiclesByJobType[jobType] = Number(vehiclesByJobType[jobType] ?? 0) + 1;

  await client.send(
    new PutCommand({
      TableName: process.env.OPS_TABLE_NAME,
      Item: {
        ...key,
        entityType: 'dailySummary',
        centerId: job.centerId,
        date,
        totalCollected: Number(existing.Item?.totalCollected ?? 0) + total,
        cashCollected: Number(existing.Item?.cashCollected ?? 0) + cash,
        upiCollected: Number(existing.Item?.upiCollected ?? 0) + upi,
        vehicleCount: Number(existing.Item?.vehicleCount ?? 0) + 1,
        vehiclesByJobType,
        updatedAt: now,
      },
    }),
  );
}

async function readCenterSummary(enterpriseId, centerId, date, { reconcile = false } = {}) {
  if (reconcile) {
    return rebuildCenterSummary(enterpriseId, centerId, date);
  }

  const existing = await client.send(
    new GetCommand({
      TableName: process.env.OPS_TABLE_NAME,
      Key: keys(enterpriseId, summarySk(centerId, date)),
    }),
  );
  if (existing.Item) {
    return existing.Item;
  }
  return rebuildCenterSummary(enterpriseId, centerId, date);
}

async function readLiveDailySummary({
  enterpriseId,
  date,
  scopedCenters,
  centerNames,
  includeFinancial,
  includeOperations,
  reconcile = false,
}) {
  const outlets = [];
  let latestUpdatedAt = null;

  for (const centerId of scopedCenters) {
    const item = await readCenterSummary(enterpriseId, centerId, date, {
      reconcile,
    });
    if (item.updatedAt && (!latestUpdatedAt || item.updatedAt > latestUpdatedAt)) {
      latestUpdatedAt = item.updatedAt;
    }
    outlets.push(
      formatOutlet(
        item,
        centerId,
        centerNames[centerId],
        includeFinancial,
        includeOperations,
      ),
    );
  }

  return {
    date,
    includeFinancial,
    includeOperations,
    outlets,
    asOf: latestUpdatedAt ?? new Date().toISOString(),
    dataSource: 'live',
  };
}

module.exports = {
  applyJobCompletion,
  readLiveDailySummary,
  isTodayUtc,
  rebuildCenterSummary,
};
