const { randomUUID } = require('crypto');
const {
  GetCommand,
  PutCommand,
  DeleteCommand,
  QueryCommand,
} = require('@aws-sdk/lib-dynamodb');
const { client, keys } = require('../shared/ddb');
const { HttpError } = require('../shared/http');

function normalizePlate(value) {
  return value.replace(/[^A-Za-z0-9]/g, '').toUpperCase();
}

function vehicleToJson(v) {
  const out = {
    vehicleId: v.vehicleId,
    enterpriseId: v.enterpriseId,
    registrationNumber: v.registrationNumber,
  };
  if (v.centerId) out.centerId = v.centerId;
  if (v.make) out.make = v.make;
  if (v.model) out.model = v.model;
  if (v.color) out.color = v.color;
  if (v.vehicleType) out.vehicleType = v.vehicleType;
  if (v.ownerName) out.ownerName = v.ownerName;
  if (v.ownerPhone) out.ownerPhone = v.ownerPhone;
  if (v.patronId) out.patronId = v.patronId;
  if (v.loyaltyTier) out.loyaltyTier = v.loyaltyTier;
  return out;
}

async function findByPlate(enterpriseId, registrationNumber) {
  const plate = normalizePlate(registrationNumber);
  const result = await client.send(
    new QueryCommand({
      TableName: process.env.OPS_TABLE_NAME,
      KeyConditionExpression: 'pk = :pk AND begins_with(sk, :prefix)',
      FilterExpression: 'registrationNumber = :plate',
      ExpressionAttributeValues: {
        ':pk': keys(enterpriseId, '').pk,
        ':prefix': 'VEHICLE#',
        ':plate': plate,
      },
    }),
  );
  return result.Items?.[0] ?? null;
}

async function listVehicles(enterpriseId, filters = {}) {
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
  let items = result.Items ?? [];
  if (filters.registrationNumber) {
    const plate = normalizePlate(filters.registrationNumber);
    items = items.filter((v) => v.registrationNumber === plate);
  }
  if (filters.centerId) {
    items = items.filter((v) => v.centerId === filters.centerId);
  }
  return items.map(vehicleToJson);
}

async function createVehicle(enterpriseId, body) {
  if (!body.registrationNumber) throw new HttpError(400, 'registrationNumber is required');
  const plate = normalizePlate(body.registrationNumber);
  const existing = await findByPlate(enterpriseId, plate);
  if (existing) throw new HttpError(409, 'Vehicle with this registration already exists');
  const vehicleId = `${enterpriseId}-vehicle-${Date.now()}`;
  const item = {
    ...keys(enterpriseId, `VEHICLE#${vehicleId}`),
    entityType: 'vehicle',
    vehicleId,
    enterpriseId,
    registrationNumber: plate,
    centerId: body.centerId ?? null,
    make: body.make ?? null,
    model: body.model ?? null,
    color: body.color ?? null,
    vehicleType: body.vehicleType ?? null,
    ownerName: body.ownerName ?? null,
    ownerPhone: body.ownerPhone ?? null,
    patronId: null,
    createdAt: new Date().toISOString(),
  };
  await client.send(
    new PutCommand({ TableName: process.env.OPS_TABLE_NAME, Item: item }),
  );

  if (body.ownerPhone) {
    const { ensurePatronForPhone, linkVehicleToPatron, isValidPhone } =
      require('./patronsService');
    if (isValidPhone(body.ownerPhone)) {
      const patron = await ensurePatronForPhone(
        enterpriseId,
        body.ownerPhone,
        body.ownerName,
      );
      const linked = await linkVehicleToPatron(
        enterpriseId,
        vehicleId,
        patron.patronId,
      );
      return vehicleToJson(linked);
    }
  }

  return vehicleToJson(item);
}

async function getVehicle(enterpriseId, vehicleId) {
  const result = await client.send(
    new GetCommand({
      TableName: process.env.OPS_TABLE_NAME,
      Key: keys(enterpriseId, `VEHICLE#${vehicleId}`),
    }),
  );
  if (!result.Item) throw new HttpError(404, 'Vehicle not found');
  return vehicleToJson(result.Item);
}

async function updateVehicle(enterpriseId, vehicleId, body) {
  const key = keys(enterpriseId, `VEHICLE#${vehicleId}`);
  const existing = await client.send(
    new GetCommand({ TableName: process.env.OPS_TABLE_NAME, Key: key }),
  );
  if (!existing.Item) throw new HttpError(404, 'Vehicle not found');
  const updated = {
    ...existing.Item,
    centerId: body.centerId ?? existing.Item.centerId,
    make: body.make ?? existing.Item.make,
    model: body.model ?? existing.Item.model,
    color: body.color ?? existing.Item.color,
    vehicleType: body.vehicleType ?? existing.Item.vehicleType,
    ownerName: body.ownerName ?? existing.Item.ownerName,
    ownerPhone: body.ownerPhone ?? existing.Item.ownerPhone,
  };
  if (body.registrationNumber) {
    updated.registrationNumber = normalizePlate(body.registrationNumber);
  }
  await client.send(
    new PutCommand({ TableName: process.env.OPS_TABLE_NAME, Item: updated }),
  );

  const ownerPhone = updated.ownerPhone;
  if (ownerPhone) {
    const { ensurePatronForPhone, linkVehicleToPatron, isValidPhone } =
      require('./patronsService');
    if (isValidPhone(ownerPhone)) {
      const patron = await ensurePatronForPhone(
        enterpriseId,
        ownerPhone,
        updated.ownerName,
      );
      const linked = await linkVehicleToPatron(
        enterpriseId,
        vehicleId,
        patron.patronId,
      );
      return vehicleToJson(linked);
    }
  }

  return vehicleToJson(updated);
}

async function deleteVehicle(enterpriseId, vehicleId) {
  await client.send(
    new DeleteCommand({
      TableName: process.env.OPS_TABLE_NAME,
      Key: keys(enterpriseId, `VEHICLE#${vehicleId}`),
    }),
  );
}

async function lookupVehicle(enterpriseId, registrationNumber) {
  const vehicle = await findByPlate(enterpriseId, registrationNumber);
  if (!vehicle) return null;
  return {
    vehicle: vehicleToJson(vehicle),
    customer: {
      name: vehicle.ownerName ?? null,
      phone: vehicle.ownerPhone ?? null,
    },
    loyaltyTier: vehicle.loyaltyTier ?? null,
  };
}

async function listVehicleImages(enterpriseId, vehicleId, limit = 20) {
  const result = await client.send(
    new QueryCommand({
      TableName: process.env.OPS_TABLE_NAME,
      IndexName: 'Gsi2VehicleImages',
      KeyConditionExpression: 'gsi2pk = :pk',
      ScanIndexForward: false,
      Limit: Math.min(Math.max(limit, 1), 100),
      ExpressionAttributeValues: {
        ':pk': `ENT#${enterpriseId}#VEHICLE#${vehicleId}`,
      },
    }),
  );
  return (result.Items ?? []).map((img) => ({
    imageId: img.imageId,
    jobId: img.jobId,
    vehicleId: img.vehicleId,
    segment: img.segment,
    byteSize: img.byteSize,
    contentType: img.contentType,
    createdAt: img.createdAt,
  }));
}

module.exports = {
  listVehicles,
  createVehicle,
  getVehicle,
  updateVehicle,
  deleteVehicle,
  lookupVehicle,
  listVehicleImages,
  vehicleToJson,
  normalizePlate,
  findByPlate,
};
