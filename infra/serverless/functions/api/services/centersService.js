const { randomUUID } = require('crypto');
const {
  GetCommand,
  PutCommand,
  DeleteCommand,
  QueryCommand,
} = require('@aws-sdk/lib-dynamodb');
const { client, keys, centerIdFromItem } = require('../shared/ddb');
const { HttpError } = require('../shared/http');

const MATRIX_VEHICLE_TYPES = [
  'Hatchback',
  'Bike',
  'Sedan',
  'SUV',
  'Mini-SUV',
  'Others',
];

const JOB_TYPES = [
  'Full Wash',
  'Body Wash',
  'Polish & Wax',
  'Interior Deep Clean',
];

function vehicleTypeKey(vehicleType) {
  if (!vehicleType || !String(vehicleType).trim()) return 'Others';
  const trimmed = String(vehicleType).trim();
  if (MATRIX_VEHICLE_TYPES.includes(trimmed) && trimmed !== 'Others') {
    return trimmed;
  }
  if (trimmed === 'Others') return 'Others';
  return 'Others';
}

function servicePriceSk(centerId, vehicleType, jobType) {
  return `CENTER_PRICE#${centerId}#${vehicleType}#${jobType}`;
}

async function listCenters(enterpriseId) {
  const result = await client.send(
    new QueryCommand({
      TableName: process.env.OPS_TABLE_NAME,
      KeyConditionExpression: 'pk = :pk AND begins_with(sk, :prefix)',
      ExpressionAttributeValues: {
        ':pk': keys(enterpriseId, '').pk,
        ':prefix': 'CENTER#',
      },
    }),
  );
  const centers = result.Items ?? [];
  const baysResult = await client.send(
    new QueryCommand({
      TableName: process.env.OPS_TABLE_NAME,
      KeyConditionExpression: 'pk = :pk AND begins_with(sk, :prefix)',
      ExpressionAttributeValues: {
        ':pk': keys(enterpriseId, '').pk,
        ':prefix': 'BAY#',
      },
    }),
  );
  const bays = baysResult.Items ?? [];
  return centers.map((c) => ({
    centerId: centerIdFromItem(c),
    enterpriseId: c.enterpriseId,
    name: c.name,
    bays: bays
      .filter((b) => b.centerId === c.centerId)
      .map((b) => ({
        bayId: b.bayId,
        centerId: b.centerId,
        label: b.label,
        isActive: b.isActive !== false,
      })),
  }));
}

async function createCenter(enterpriseId, body) {
  if (!body.name?.trim()) throw new HttpError(400, 'name is required');
  const centerId = `${enterpriseId}-center-${Date.now()}`;
  const item = {
    ...keys(enterpriseId, `CENTER#${centerId}`),
    entityType: 'center',
    centerId,
    enterpriseId,
    name: body.name.trim(),
    createdAt: new Date().toISOString(),
  };
  await client.send(
    new PutCommand({ TableName: process.env.OPS_TABLE_NAME, Item: item }),
  );
  return { centerId, enterpriseId, name: item.name, bays: [] };
}

async function getCenter(enterpriseId, centerId) {
  const centers = await listCenters(enterpriseId);
  const center = centers.find((c) => c.centerId === centerId);
  if (!center) throw new HttpError(404, 'Center not found');
  return center;
}

async function updateCenter(enterpriseId, centerId, body) {
  const key = keys(enterpriseId, `CENTER#${centerId}`);
  const existing = await client.send(
    new GetCommand({ TableName: process.env.OPS_TABLE_NAME, Key: key }),
  );
  if (!existing.Item) throw new HttpError(404, 'Center not found');
  const updated = { ...existing.Item, name: body.name?.trim() || existing.Item.name };
  await client.send(
    new PutCommand({ TableName: process.env.OPS_TABLE_NAME, Item: updated }),
  );
  return getCenter(enterpriseId, centerId);
}

async function hasActiveJobsForCenter(enterpriseId, centerId) {
  const statuses = ['Queued', 'Pending', 'In Progress'];
  for (const status of statuses) {
    const jobs = await client.send(
      new QueryCommand({
        TableName: process.env.OPS_TABLE_NAME,
        IndexName: 'Gsi1CenterJobs',
        KeyConditionExpression: 'gsi1pk = :pk',
        ExpressionAttributeValues: {
          ':pk': `ENT#${enterpriseId}#CENTER#${centerId}#STATUS#${status}`,
        },
        Limit: 1,
      }),
    );
    if (jobs.Items?.length) {
      return true;
    }
  }
  return false;
}

async function unassignUsersFromCenter(enterpriseId, centerId) {
  const result = await client.send(
    new QueryCommand({
      TableName: process.env.OPS_TABLE_NAME,
      KeyConditionExpression: 'pk = :pk AND begins_with(sk, :prefix)',
      FilterExpression: 'centerId = :centerId',
      ExpressionAttributeValues: {
        ':pk': keys(enterpriseId, '').pk,
        ':prefix': 'USER#',
        ':centerId': centerId,
      },
    }),
  );
  for (const user of result.Items ?? []) {
    await client.send(
      new PutCommand({
        TableName: process.env.OPS_TABLE_NAME,
        Item: { ...user, centerId: null },
      }),
    );
  }
}

async function deleteCenter(enterpriseId, centerId) {
  if (await hasActiveJobsForCenter(enterpriseId, centerId)) {
    throw new HttpError(
      409,
      'Center cannot be deleted while it has queued or in-progress jobs',
    );
  }

  await unassignUsersFromCenter(enterpriseId, centerId);
  const bays = await listBays(enterpriseId, centerId);
  for (const bay of bays) {
    await client.send(
      new DeleteCommand({
        TableName: process.env.OPS_TABLE_NAME,
        Key: keys(enterpriseId, `BAY#${bay.bayId}`),
      }),
    );
  }
  const prices = await listServicePrices(enterpriseId, centerId);
  for (const entry of prices) {
    await client.send(
      new DeleteCommand({
        TableName: process.env.OPS_TABLE_NAME,
        Key: keys(
          enterpriseId,
          servicePriceSk(centerId, entry.vehicleType, entry.jobType),
        ),
      }),
    );
  }
  await client.send(
    new DeleteCommand({
      TableName: process.env.OPS_TABLE_NAME,
      Key: keys(enterpriseId, `CENTER#${centerId}`),
    }),
  );
}

async function listBays(enterpriseId, centerId) {
  const result = await client.send(
    new QueryCommand({
      TableName: process.env.OPS_TABLE_NAME,
      KeyConditionExpression: 'pk = :pk AND begins_with(sk, :prefix)',
      FilterExpression: 'centerId = :centerId',
      ExpressionAttributeValues: {
        ':pk': keys(enterpriseId, '').pk,
        ':prefix': 'BAY#',
        ':centerId': centerId,
      },
    }),
  );
  return (result.Items ?? []).map((b) => ({
    bayId: b.bayId,
    centerId: b.centerId,
    label: b.label,
    isActive: b.isActive !== false,
  }));
}

async function createBay(enterpriseId, centerId, body) {
  await getCenter(enterpriseId, centerId);
  const bayId = `${enterpriseId}-bay-${Date.now()}`;
  const item = {
    ...keys(enterpriseId, `BAY#${bayId}`),
    entityType: 'bay',
    bayId,
    centerId,
    enterpriseId,
    label: body.label?.trim() || 'Bay',
    isActive: body.isActive !== false,
    createdAt: new Date().toISOString(),
  };
  await client.send(
    new PutCommand({ TableName: process.env.OPS_TABLE_NAME, Item: item }),
  );
  return {
    bayId: item.bayId,
    centerId: item.centerId,
    label: item.label,
    isActive: item.isActive,
  };
}

async function updateBay(enterpriseId, centerId, bayId, body) {
  const key = keys(enterpriseId, `BAY#${bayId}`);
  const existing = await client.send(
    new GetCommand({ TableName: process.env.OPS_TABLE_NAME, Key: key }),
  );
  if (!existing.Item || existing.Item.centerId !== centerId) {
    throw new HttpError(404, 'Bay not found');
  }
  const updated = {
    ...existing.Item,
    label: body.label ?? existing.Item.label,
    isActive: body.isActive ?? existing.Item.isActive,
  };
  await client.send(
    new PutCommand({ TableName: process.env.OPS_TABLE_NAME, Item: updated }),
  );
  return {
    bayId: updated.bayId,
    centerId: updated.centerId,
    label: updated.label,
    isActive: updated.isActive !== false,
  };
}

async function deleteBay(enterpriseId, centerId, bayId) {
  const key = keys(enterpriseId, `BAY#${bayId}`);
  const existing = await client.send(
    new GetCommand({ TableName: process.env.OPS_TABLE_NAME, Key: key }),
  );
  if (!existing.Item || existing.Item.centerId !== centerId) {
    throw new HttpError(404, 'Bay not found');
  }
  await client.send(
    new DeleteCommand({ TableName: process.env.OPS_TABLE_NAME, Key: key }),
  );
}

async function listServicePrices(enterpriseId, centerId) {
  await getCenter(enterpriseId, centerId);
  const result = await client.send(
    new QueryCommand({
      TableName: process.env.OPS_TABLE_NAME,
      KeyConditionExpression: 'pk = :pk AND begins_with(sk, :prefix)',
      ExpressionAttributeValues: {
        ':pk': keys(enterpriseId, '').pk,
        ':prefix': `CENTER_PRICE#${centerId}#`,
      },
    }),
  );
  return (result.Items ?? []).map((item) => ({
    vehicleType: item.vehicleType,
    jobType: item.jobType,
    price: item.price ?? null,
  }));
}

async function replaceServicePrices(enterpriseId, centerId, body) {
  await getCenter(enterpriseId, centerId);
  const prices = body.prices ?? [];
  for (const entry of prices) {
    if (!MATRIX_VEHICLE_TYPES.includes(entry.vehicleType)) {
      throw new HttpError(
        400,
        `vehicleType must be one of: ${MATRIX_VEHICLE_TYPES.join(', ')}`,
      );
    }
    if (!JOB_TYPES.includes(entry.jobType)) {
      throw new HttpError(
        400,
        `jobType must be one of: ${JOB_TYPES.join(', ')}`,
      );
    }
    if (entry.price != null && Number(entry.price) < 0) {
      throw new HttpError(400, 'price cannot be negative');
    }
  }

  const existing = await listServicePrices(enterpriseId, centerId);
  for (const entry of existing) {
    await client.send(
      new DeleteCommand({
        TableName: process.env.OPS_TABLE_NAME,
        Key: keys(
          enterpriseId,
          servicePriceSk(centerId, entry.vehicleType, entry.jobType),
        ),
      }),
    );
  }

  for (const entry of prices) {
    if (entry.price == null) continue;
    const item = {
      ...keys(
        enterpriseId,
        servicePriceSk(centerId, entry.vehicleType, entry.jobType),
      ),
      entityType: 'centerServicePrice',
      centerId,
      enterpriseId,
      vehicleType: entry.vehicleType,
      jobType: entry.jobType,
      price: Number(entry.price),
      updatedAt: new Date().toISOString(),
    };
    await client.send(
      new PutCommand({ TableName: process.env.OPS_TABLE_NAME, Item: item }),
    );
  }

  return listServicePrices(enterpriseId, centerId);
}

async function lookupServicePrice(enterpriseId, centerId, vehicleType, jobType) {
  if (!jobType || !JOB_TYPES.includes(jobType)) return 0;
  const vtKey = vehicleTypeKey(vehicleType);
  const key = keys(
    enterpriseId,
    servicePriceSk(centerId, vtKey, jobType),
  );
  const existing = await client.send(
    new GetCommand({ TableName: process.env.OPS_TABLE_NAME, Key: key }),
  );
  if (!existing.Item || existing.Item.price == null) return 0;
  return Number(existing.Item.price);
}

module.exports = {
  listCenters,
  createCenter,
  getCenter,
  updateCenter,
  deleteCenter,
  listBays,
  createBay,
  updateBay,
  deleteBay,
  listServicePrices,
  replaceServicePrices,
  lookupServicePrice,
  vehicleTypeKey,
};
