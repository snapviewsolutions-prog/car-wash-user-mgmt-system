const {
  GetCommand,
  PutCommand,
  QueryCommand,
  UpdateCommand,
} = require('@aws-sdk/lib-dynamodb');
const { client, keys } = require('../shared/ddb');
const { HttpError } = require('../shared/http');
const { getVehicle } = require('./vehiclesService');
const {
  VALID_TRANSITIONS,
  parseDeliveryDeadlineTime,
  jobToJson,
  gsi1Keys,
  computeDispatchOrder,
  isWaiting,
} = require('./queueLogic');

function formatJobId(vehicleId, centerId, nowUtc) {
  const dd = String(nowUtc.getUTCDate()).padStart(2, '0');
  const mm = String(nowUtc.getUTCMonth() + 1).padStart(2, '0');
  const yyyy = nowUtc.getUTCFullYear();
  const hh = String(nowUtc.getUTCHours()).padStart(2, '0');
  const min = String(nowUtc.getUTCMinutes()).padStart(2, '0');
  const ss = String(nowUtc.getUTCSeconds()).padStart(2, '0');
  return `${vehicleId}-${centerId}-none-${dd}::${mm}::${yyyy}.${hh}${min}${ss}`;
}

async function queryJobsByCenterStatus(enterpriseId, centerId, status) {
  const result = await client.send(
    new QueryCommand({
      TableName: process.env.OPS_TABLE_NAME,
      IndexName: 'Gsi1CenterJobs',
      KeyConditionExpression: 'gsi1pk = :pk',
      ExpressionAttributeValues: {
        ':pk': `ENT#${enterpriseId}#CENTER#${centerId}#STATUS#${status}`,
      },
    }),
  );
  return result.Items ?? [];
}

async function listJobs(enterpriseId, filters = {}) {
  let items = [];
  if (filters.centerId && filters.status) {
    items = await queryJobsByCenterStatus(
      enterpriseId,
      filters.centerId,
      filters.status,
    );
  } else if (filters.centerId) {
    for (const status of ['Queued', 'Pending', 'InProgress', 'AwaitingPayment', 'Completed', 'Cancelled']) {
      const batch = await queryJobsByCenterStatus(
        enterpriseId,
        filters.centerId,
        status,
      );
      items.push(...batch);
    }
  } else {
    const result = await client.send(
      new QueryCommand({
        TableName: process.env.OPS_TABLE_NAME,
        KeyConditionExpression: 'pk = :pk AND begins_with(sk, :prefix)',
        ExpressionAttributeValues: {
          ':pk': keys(enterpriseId, '').pk,
          ':prefix': 'JOB#',
        },
      }),
    );
    items = result.Items ?? [];
  }
  if (filters.vehicleId) {
    items = items.filter((j) => j.vehicleId === filters.vehicleId);
  }
  return items.map((j) => jobToJson(j));
}

async function getJob(enterpriseId, jobId) {
  const result = await client.send(
    new GetCommand({
      TableName: process.env.OPS_TABLE_NAME,
      Key: keys(enterpriseId, `JOB#${jobId}`),
    }),
  );
  if (!result.Item) throw new HttpError(404, 'Job not found');
  return jobToJson(result.Item);
}

async function liveQueue(enterpriseId, centerId) {
  const nowUtc = new Date();
  const waiting = [
    ...(await queryJobsByCenterStatus(enterpriseId, centerId, 'Queued')),
    ...(await queryJobsByCenterStatus(enterpriseId, centerId, 'Pending')),
  ];
  const inProgress = await queryJobsByCenterStatus(
    enterpriseId,
    centerId,
    'InProgress',
  );
  const awaitingPayment = await queryJobsByCenterStatus(
    enterpriseId,
    centerId,
    'AwaitingPayment',
  );
  const ordered = computeDispatchOrder(waiting, inProgress, nowUtc);

  const decorate = (job, extras = {}) => {
    const isImmediate = !job.requestedDeliveryAt;
    let deadlineWarning = false;
    if (job.requestedDeliveryAt) {
      const diff =
        new Date(job.requestedDeliveryAt).getTime() - nowUtc.getTime();
      deadlineWarning = diff > 0 && diff <= 15 * 60000;
    }
    return jobToJson(job, {
      isImmediate,
      deadlineWarning,
      ...extras,
    });
  };

  const inProgressJobs = inProgress.map((job) => decorate(job));
  const awaitingJobs = awaitingPayment.map((job) => decorate(job));
  const queuedJobs = ordered.map((job, index) =>
    decorate(job, { queuePosition: index + 1 }),
  );

  return [...inProgressJobs, ...awaitingJobs, ...queuedJobs];
}

async function createJob(enterpriseId, body, auth) {
  const { vehicleId, centerId } = body;
  if (!vehicleId || !centerId) {
    throw new HttpError(400, 'vehicleId and centerId are required');
  }
  const vehicle = await getVehicle(enterpriseId, vehicleId);
  const nowUtc = new Date();
  let requestedDeliveryAt = body.requestedDeliveryAt ?? null;
  if (body.deliveryDeadlineTime) {
    requestedDeliveryAt = parseDeliveryDeadlineTime(
      body.deliveryDeadlineTime,
      nowUtc,
    );
  }
  const createdAt = nowUtc.toISOString();
  const jobId = formatJobId(vehicleId, centerId, nowUtc);
  const status = 'Queued';
  const item = {
    ...keys(enterpriseId, `JOB#${jobId}`),
    entityType: 'job',
    jobId,
    enterpriseId,
    centerId,
    vehicleId,
    status,
    registrationNumber: vehicle.registrationNumber,
    ownerPhone: vehicle.ownerPhone ?? null,
    bayId: body.bayId ?? null,
    technicianId:
      body.technicianId ??
      (auth.role === 'TECHNICIAN' ? auth.userId : null),
    price: body.price ?? null,
    make: body.make ?? vehicle.make ?? null,
    model: body.model ?? vehicle.model ?? null,
    color: body.color ?? vehicle.color ?? null,
    vehicleType: body.vehicleType ?? vehicle.vehicleType ?? null,
    jobType: body.jobType ?? null,
    requestedDeliveryAt,
    expectedDeliveryAt: null,
    createdAt,
    ...gsi1Keys(enterpriseId, centerId, status, createdAt, jobId),
  };
  await client.send(
    new PutCommand({ TableName: process.env.OPS_TABLE_NAME, Item: item }),
  );
  return jobToJson(item);
}

async function saveJob(item, oldStatus) {
  if (oldStatus && oldStatus !== item.status) {
    Object.assign(
      item,
      gsi1Keys(
        item.enterpriseId,
        item.centerId,
        item.status,
        item.createdAt,
        item.jobId,
      ),
    );
  }
  await client.send(
    new PutCommand({ TableName: process.env.OPS_TABLE_NAME, Item: item }),
  );
  if (item.status === 'Completed' && oldStatus !== 'Completed') {
    try {
      const { applyJobCompletion } = require('./dailySummaryRollup');
      await applyJobCompletion(item.enterpriseId, item);
    } catch (error) {
      console.error('daily summary rollup failed after job completion', error);
    }
    if (item.patronId) {
      try {
        const { recordPatronJobCompletion } = require('./patronsService');
        await recordPatronJobCompletion(
          item.enterpriseId,
          item.patronId,
          item.amountPaid ?? item.price,
        );
      } catch (error) {
        console.error('patron loyalty update failed after job completion', error);
      }
    }
  }
  return jobToJson(item);
}

async function patchJob(enterpriseId, jobId, body) {
  const key = keys(enterpriseId, `JOB#${jobId}`);
  const existing = await client.send(
    new GetCommand({ TableName: process.env.OPS_TABLE_NAME, Key: key }),
  );
  if (!existing.Item) throw new HttpError(404, 'Job not found');
  const job = { ...existing.Item };
  const oldStatus = job.status;

  if (body.status && body.status !== job.status) {
    const allowed = VALID_TRANSITIONS[job.status] ?? [];
    if (!allowed.includes(body.status)) {
      throw new HttpError(409, 'Invalid status transition', {
        fromStatus: job.status,
        toStatus: body.status,
      });
    }
    if (job.status === 'Completed' || job.status === 'Cancelled') {
      throw new HttpError(409, 'Job cannot be modified in terminal status');
    }
    job.status = body.status;
    if (body.status === 'InProgress') {
      job.startedAt = job.startedAt || new Date().toISOString();
    }
    if (body.status === 'AwaitingPayment') {
      job.bayId = null;
      if (body.price === undefined) {
        const { lookupServicePrice } = require('./centersService');
        job.price = await lookupServicePrice(
          enterpriseId,
          job.centerId,
          job.vehicleType,
          job.jobType,
        );
      }
    }
    if (body.status === 'Completed') {
      validatePayment(body);
      job.paymentMethod = body.paymentMethod;
      job.amountPaid = Number(body.amountPaid);
      job.cashAmount = body.cashAmount ?? null;
      job.upiAmount = body.upiAmount ?? null;
      job.completedAt = new Date().toISOString();
      job.bayId = null;
      const { resolvePatronForVehicle } = require('./patronsService');
      const patronId = await resolvePatronForVehicle(enterpriseId, job.vehicleId);
      if (patronId) {
        job.patronId = patronId;
      }
    }
    if (body.status === 'Cancelled') {
      job.cancelledAt = new Date().toISOString();
    }
  }

  if (body.bayId !== undefined) job.bayId = body.bayId;
  if (body.technicianId !== undefined) job.technicianId = body.technicianId;
  if (body.price !== undefined) job.price = body.price;
  if (body.jobType !== undefined) job.jobType = body.jobType;

  return saveJob(job, oldStatus);
}

function validatePayment(body) {
  if (!body.paymentMethod || !body.amountPaid || Number(body.amountPaid) <= 0) {
    throw new HttpError(400, 'paymentMethod and amountPaid are required to complete');
  }
  if (body.paymentMethod === 'UPI+Cash') {
    const cash = Number(body.cashAmount);
    const upi = Number(body.upiAmount);
    if (!(cash > 0 && upi > 0)) {
      throw new HttpError(400, 'cashAmount and upiAmount required for UPI+Cash');
    }
    const sum = cash + upi;
    if (Math.abs(sum - Number(body.amountPaid)) > 0.01) {
      throw new HttpError(400, 'cashAmount + upiAmount must equal amountPaid');
    }
  }
}

module.exports = {
  listJobs,
  getJob,
  liveQueue,
  createJob,
  patchJob,
};
