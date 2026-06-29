const { randomUUID } = require('crypto');
const {
  GetCommand,
  PutCommand,
  QueryCommand,
  DeleteCommand,
} = require('@aws-sdk/lib-dynamodb');
const { client, keys } = require('../shared/ddb');
const { HttpError } = require('../shared/http');

function normalizePhone(phone) {
  const digits = phone.replace(/\D/g, '');
  if (digits.length >= 10) return digits.slice(-10);
  return digits;
}

function maskPhone(phone) {
  const n = normalizePhone(phone);
  return n.length >= 4 ? `****${n.slice(-4)}` : '****';
}

function isValidPhone(phone) {
  const normalized = normalizePhone(phone);
  return /^[6-9]\d{9}$/.test(normalized);
}

async function queryAllVehicles(enterpriseId) {
  const result = await client.send(
    new QueryCommand({
      TableName: process.env.OPS_TABLE_NAME,
      KeyConditionExpression: 'pk = :pk AND begins_with(sk, :prefix)',
      ExpressionAttributeValues: {
        ':pk': keys(enterpriseId, '').pk,
        ':prefix': 'VEHICLE#',
      },
    }),
  );
  return result.Items ?? [];
}

async function queryAllPatrons(enterpriseId) {
  const result = await client.send(
    new QueryCommand({
      TableName: process.env.OPS_TABLE_NAME,
      KeyConditionExpression: 'pk = :pk AND begins_with(sk, :prefix)',
      ExpressionAttributeValues: {
        ':pk': keys(enterpriseId, '').pk,
        ':prefix': 'PATRON#',
      },
    }),
  );
  return result.Items ?? [];
}

async function findByPrimaryPhone(enterpriseId, phone) {
  const normalized = normalizePhone(phone);
  const patrons = await queryAllPatrons(enterpriseId);
  return (
    patrons.find((p) => normalizePhone(p.primaryPhone) === normalized) ?? null
  );
}

async function refreshPatronVehicleCount(enterpriseId, patronId) {
  const vehicles = await queryAllVehicles(enterpriseId);
  const vehicleCount = vehicles.filter((v) => v.patronId === patronId).length;
  const result = await client.send(
    new GetCommand({
      TableName: process.env.OPS_TABLE_NAME,
      Key: keys(enterpriseId, `PATRON#${patronId}`),
    }),
  );
  if (!result.Item) return;
  await client.send(
    new PutCommand({
      TableName: process.env.OPS_TABLE_NAME,
      Item: { ...result.Item, vehicleCount, updatedAt: new Date().toISOString() },
    }),
  );
}

async function ensurePatronForPhone(enterpriseId, rawPhone, displayName) {
  const phone = normalizePhone(rawPhone);
  if (!isValidPhone(phone)) {
    throw new HttpError(400, 'Phone must be a valid 10-digit Indian mobile number.');
  }

  const existing = await findByPrimaryPhone(enterpriseId, phone);
  if (existing) {
    if (displayName?.trim()) {
      const updated = {
        ...existing,
        displayName: displayName.trim(),
        updatedAt: new Date().toISOString(),
      };
      await client.send(
        new PutCommand({ TableName: process.env.OPS_TABLE_NAME, Item: updated }),
      );
      return updated;
    }
    return existing;
  }

  const now = new Date().toISOString();
  const patronId = randomUUID();
  const item = {
    ...keys(enterpriseId, `PATRON#${patronId}`),
    entityType: 'patron',
    patronId,
    enterpriseId,
    primaryPhone: phone,
    displayName: displayName?.trim() || null,
    tier: 'Bronze',
    visitsLast365d: 0,
    spendInrLast365d: 0,
    weightedScore: 0,
    vehicleCount: 0,
    createdAt: now,
    updatedAt: now,
  };
  await client.send(
    new PutCommand({ TableName: process.env.OPS_TABLE_NAME, Item: item }),
  );
  return item;
}

async function linkVehicleToPatron(enterpriseId, vehicleId, patronId) {
  const vehicleKey = keys(enterpriseId, `VEHICLE#${vehicleId}`);
  const vehicleResult = await client.send(
    new GetCommand({ TableName: process.env.OPS_TABLE_NAME, Key: vehicleKey }),
  );
  if (!vehicleResult.Item) {
    throw new HttpError(404, 'Vehicle not found');
  }

  const patronResult = await client.send(
    new GetCommand({
      TableName: process.env.OPS_TABLE_NAME,
      Key: keys(enterpriseId, `PATRON#${patronId}`),
    }),
  );
  if (!patronResult.Item) {
    throw new HttpError(404, 'Patron not found');
  }

  const updatedVehicle = {
    ...vehicleResult.Item,
    patronId,
    loyaltyTier: patronResult.Item.tier || 'Bronze',
  };
  await client.send(
    new PutCommand({ TableName: process.env.OPS_TABLE_NAME, Item: updatedVehicle }),
  );
  await refreshPatronVehicleCount(enterpriseId, patronId);
  return updatedVehicle;
}

async function ensurePatronsFromUnlinkedVehicles(enterpriseId) {
  const vehicles = await queryAllVehicles(enterpriseId);
  for (const vehicle of vehicles) {
    if (vehicle.patronId || !vehicle.ownerPhone) continue;
    if (!isValidPhone(vehicle.ownerPhone)) continue;
    try {
      const patron = await ensurePatronForPhone(
        enterpriseId,
        vehicle.ownerPhone,
        vehicle.ownerName,
      );
      await linkVehicleToPatron(enterpriseId, vehicle.vehicleId, patron.patronId);
    } catch {
      // Skip conflicts during backfill.
    }
  }
}

async function resolvePatronForVehicle(enterpriseId, vehicleId) {
  const result = await client.send(
    new GetCommand({
      TableName: process.env.OPS_TABLE_NAME,
      Key: keys(enterpriseId, `VEHICLE#${vehicleId}`),
    }),
  );
  if (!result.Item) return null;
  const vehicle = result.Item;
  if (vehicle.patronId) return vehicle.patronId;
  if (!vehicle.ownerPhone || !isValidPhone(vehicle.ownerPhone)) return null;
  try {
    const patron = await ensurePatronForPhone(
      enterpriseId,
      vehicle.ownerPhone,
      vehicle.ownerName,
    );
    await linkVehicleToPatron(enterpriseId, vehicleId, patron.patronId);
    return patron.patronId;
  } catch {
    return null;
  }
}

async function recordPatronJobCompletion(enterpriseId, patronId, amountPaid) {
  const result = await client.send(
    new GetCommand({
      TableName: process.env.OPS_TABLE_NAME,
      Key: keys(enterpriseId, `PATRON#${patronId}`),
    }),
  );
  if (!result.Item) return;
  const amount = Number(amountPaid ?? 0);
  const updated = {
    ...result.Item,
    visitsLast365d: (result.Item.visitsLast365d ?? 0) + 1,
    spendInrLast365d: Number(result.Item.spendInrLast365d ?? 0) + amount,
    updatedAt: new Date().toISOString(),
  };
  await client.send(
    new PutCommand({ TableName: process.env.OPS_TABLE_NAME, Item: updated }),
  );
}

function patronSummary(p, role) {
  if (role === 'SUPERVISOR') {
    return {
      patronId: p.patronId,
      displayName: p.displayName ?? null,
      tier: p.tier || 'Bronze',
      vehicleCount: p.vehicleCount ?? 0,
      maskedPrimaryPhone: maskPhone(p.primaryPhone),
    };
  }
  return {
    patronId: p.patronId,
    displayName: p.displayName ?? null,
    tier: p.tier || 'Bronze',
    vehicleCount: p.vehicleCount ?? 0,
    primaryPhone: p.primaryPhone,
    visitsLast365d: p.visitsLast365d ?? 0,
    spendInrLast365d: p.spendInrLast365d ?? 0,
    weightedScore: p.weightedScore ?? 0,
  };
}

async function listPatrons(enterpriseId, filters, role) {
  await ensurePatronsFromUnlinkedVehicles(enterpriseId);

  let items = await queryAllPatrons(enterpriseId);
  const vehicles = await queryAllVehicles(enterpriseId);
  const vehicleCounts = {};
  const platesByPatron = {};
  for (const vehicle of vehicles) {
    if (!vehicle.patronId) continue;
    vehicleCounts[vehicle.patronId] = (vehicleCounts[vehicle.patronId] || 0) + 1;
    if (!platesByPatron[vehicle.patronId]) {
      platesByPatron[vehicle.patronId] = [];
    }
    platesByPatron[vehicle.patronId].push(vehicle.registrationNumber || '');
  }

  if (filters.phone) {
    const p = normalizePhone(filters.phone);
    items = items.filter((x) => normalizePhone(x.primaryPhone) === p);
  }
  if (filters.tier) items = items.filter((x) => x.tier === filters.tier);
  if (filters.q) {
    const q = filters.q.toLowerCase();
    const { normalizePlate } = require('./vehiclesService');
    const qPlate = normalizePlate(filters.q).toLowerCase();
    items = items.filter((x) => {
      const nameMatch = (x.displayName || '').toLowerCase().includes(q);
      const phoneMatch = (x.primaryPhone || '').includes(q);
      const plateMatch = (platesByPatron[x.patronId] || []).some((plate) =>
        plate.toLowerCase().includes(qPlate),
      );
      return nameMatch || phoneMatch || plateMatch;
    });
  }

  return items.map((p) =>
    patronSummary(
      { ...p, vehicleCount: vehicleCounts[p.patronId] ?? p.vehicleCount ?? 0 },
      role,
    ),
  );
}

async function getPatron(enterpriseId, patronId, role) {
  const result = await client.send(
    new GetCommand({
      TableName: process.env.OPS_TABLE_NAME,
      Key: keys(enterpriseId, `PATRON#${patronId}`),
    }),
  );
  if (!result.Item) throw new HttpError(404, 'Patron not found');
  const p = result.Item;
  if (role === 'SUPERVISOR') {
    return {
      patronId: p.patronId,
      displayName: p.displayName ?? null,
      tier: p.tier || 'Bronze',
      maskedPrimaryPhone: maskPhone(p.primaryPhone),
      fastTrackActive: p.fastTrackActive === true,
      fastTrackExpiresAt: p.fastTrackExpiresAt ?? null,
    };
  }
  const secondaries = await client.send(
    new QueryCommand({
      TableName: process.env.OPS_TABLE_NAME,
      KeyConditionExpression: 'pk = :pk AND begins_with(sk, :prefix)',
      ExpressionAttributeValues: {
        ':pk': keys(enterpriseId, '').pk,
        ':prefix': `PATRONPHONE#${patronId}#`,
      },
    }),
  );
  return {
    patronId: p.patronId,
    displayName: p.displayName ?? null,
    tier: p.tier || 'Bronze',
    primaryPhone: p.primaryPhone,
    secondaryPhones: (secondaries.Items ?? []).map((s) => s.phone),
    visitsLast365d: p.visitsLast365d ?? 0,
    spendInrLast365d: p.spendInrLast365d ?? 0,
    weightedScore: p.weightedScore ?? 0,
    tierCalculatedAt: p.tierCalculatedAt ?? null,
    fastTrackActive: p.fastTrackActive === true,
    fastTrackExpiresAt: p.fastTrackExpiresAt ?? null,
  };
}

async function resolvePhone(enterpriseId, phone) {
  const normalized = normalizePhone(phone);
  const result = await client.send(
    new QueryCommand({
      TableName: process.env.OPS_TABLE_NAME,
      KeyConditionExpression: 'pk = :pk AND begins_with(sk, :prefix)',
      ExpressionAttributeValues: {
        ':pk': keys(enterpriseId, '').pk,
        ':prefix': 'PATRON#',
      },
    }),
  );
  const primary = (result.Items ?? []).find(
    (p) => normalizePhone(p.primaryPhone) === normalized,
  );
  if (primary) {
    return {
      status: 'primary',
      patron: {
        patronId: primary.patronId,
        displayName: primary.displayName ?? null,
        tier: primary.tier || 'Bronze',
        primaryPhone: primary.primaryPhone,
      },
    };
  }
  return { status: 'not_found' };
}

async function lookupPlate(enterpriseId, registrationNumber) {
  const { findByPlate } = require('./vehiclesService');
  const vehicle = await findByPlate(enterpriseId, registrationNumber);
  if (!vehicle) return { status: 'not_found' };

  let patronId = vehicle.patronId;
  if (!patronId) {
    patronId = await resolvePatronForVehicle(enterpriseId, vehicle.vehicleId);
  }

  if (patronId) {
    const patron = await getPatron(enterpriseId, patronId, 'OWNER');
    return {
      status: 'found',
      registrationNumber: vehicle.registrationNumber,
      patron: {
        patronId: patron.patronId,
        displayName: patron.displayName,
        tier: patron.tier,
        primaryPhone: patron.primaryPhone,
      },
    };
  }
  return {
    status: 'vehicle_only',
    registrationNumber: vehicle.registrationNumber,
    ownerName: vehicle.ownerName ?? null,
    message: 'Vehicle on file but not linked to a customer account.',
  };
}

async function patronVehicles(enterpriseId, patronId) {
  const [result, patronResult] = await Promise.all([
    client.send(
      new QueryCommand({
        TableName: process.env.OPS_TABLE_NAME,
        KeyConditionExpression: 'pk = :pk AND begins_with(sk, :prefix)',
        FilterExpression: 'patronId = :patronId',
        ExpressionAttributeValues: {
          ':pk': keys(enterpriseId, '').pk,
          ':prefix': 'VEHICLE#',
          ':patronId': patronId,
        },
      }),
    ),
    client.send(
      new GetCommand({
        TableName: process.env.OPS_TABLE_NAME,
        Key: keys(enterpriseId, `PATRON#${patronId}`),
      }),
    ),
  ]);
  const tier = patronResult.Item?.tier || null;
  const { vehicleToJson } = require('./vehiclesService');
  return (result.Items ?? []).map((v) =>
    vehicleToJson({ ...v, enterpriseId, loyaltyTier: tier }),
  );
}

async function addSecondaryPhone(enterpriseId, patronId, phone) {
  const normalized = normalizePhone(phone);
  const item = {
    ...keys(enterpriseId, `PATRONPHONE#${patronId}#${normalized}`),
    entityType: 'patronPhone',
    patronId,
    phone: normalized,
    createdAt: new Date().toISOString(),
  };
  await client.send(
    new PutCommand({ TableName: process.env.OPS_TABLE_NAME, Item: item }),
  );
  return { patronId, secondaryPhone: normalized };
}

async function removeSecondaryPhone(enterpriseId, patronId, phone) {
  const normalized = normalizePhone(phone);
  await client.send(
    new DeleteCommand({
      TableName: process.env.OPS_TABLE_NAME,
      Key: keys(enterpriseId, `PATRONPHONE#${patronId}#${normalized}`),
    }),
  );
}

async function updatePrimaryPhone(enterpriseId, patronId, phone) {
  const result = await client.send(
    new GetCommand({
      TableName: process.env.OPS_TABLE_NAME,
      Key: keys(enterpriseId, `PATRON#${patronId}`),
    }),
  );
  if (!result.Item) throw new HttpError(404, 'Patron not found');
  const updated = {
    ...result.Item,
    primaryPhone: normalizePhone(phone),
  };
  await client.send(
    new PutCommand({ TableName: process.env.OPS_TABLE_NAME, Item: updated }),
  );
  return updated;
}

module.exports = {
  listPatrons,
  getPatron,
  resolvePhone,
  lookupPlate,
  patronVehicles,
  addSecondaryPhone,
  removeSecondaryPhone,
  updatePrimaryPhone,
  ensurePatronForPhone,
  linkVehicleToPatron,
  resolvePatronForVehicle,
  recordPatronJobCompletion,
  normalizePhone,
  maskPhone,
  isValidPhone,
};
