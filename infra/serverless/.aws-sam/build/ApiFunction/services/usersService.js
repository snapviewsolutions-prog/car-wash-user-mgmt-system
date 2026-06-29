const bcrypt = require('bcryptjs');
const {
  GetCommand,
  PutCommand,
  QueryCommand,
} = require('@aws-sdk/lib-dynamodb');
const { client, keys } = require('../shared/ddb');
const { HttpError } = require('../shared/http');
const { userToJson } = require('./authService');

async function listUsers(enterpriseId) {
  const result = await client.send(
    new QueryCommand({
      TableName: process.env.OPS_TABLE_NAME,
      KeyConditionExpression: 'pk = :pk AND begins_with(sk, :prefix)',
      ExpressionAttributeValues: {
        ':pk': keys(enterpriseId, '').pk,
        ':prefix': 'USER#',
      },
    }),
  );
  return (result.Items ?? [])
    .filter((item) => item.isActive !== false)
    .map(userToJson);
}

async function createUser(enterpriseId, body) {
  const email = body.email?.trim().toLowerCase();
  if (!email || !body.displayName || !body.password || !body.role) {
    throw new HttpError(400, 'email, displayName, password, and role are required');
  }
  if (!['OWNER', 'SUPERVISOR', 'TECHNICIAN'].includes(body.role)) {
    throw new HttpError(400, 'Invalid role');
  }
  const existing = await client.send(
    new QueryCommand({
      TableName: process.env.OPS_TABLE_NAME,
      KeyConditionExpression: 'pk = :pk AND begins_with(sk, :prefix)',
      FilterExpression: 'email = :email',
      ExpressionAttributeValues: {
        ':pk': keys(enterpriseId, '').pk,
        ':prefix': 'USER#',
        ':email': email,
      },
    }),
  );
  if (existing.Items?.length) throw new HttpError(409, 'Email already in use');
  const userId = `${enterpriseId}-user-${Date.now()}`;
  const passwordHash = await bcrypt.hash(body.password, 10);
  const item = {
    ...keys(enterpriseId, `USER#${userId}`),
    entityType: 'user',
    userId,
    enterpriseId,
    email,
    displayName: body.displayName.trim(),
    passwordHash,
    role: body.role,
    centerId: body.centerId ?? null,
    isActive: body.isActive !== false,
    createdAt: new Date().toISOString(),
  };
  await client.send(
    new PutCommand({ TableName: process.env.OPS_TABLE_NAME, Item: item }),
  );
  return userToJson(item);
}

async function getUserById(enterpriseId, userId) {
  const result = await client.send(
    new GetCommand({
      TableName: process.env.OPS_TABLE_NAME,
      Key: keys(enterpriseId, `USER#${userId}`),
    }),
  );
  if (!result.Item) throw new HttpError(404, 'User not found');
  return userToJson(result.Item);
}

async function updateUser(enterpriseId, userId, body, auth) {
  const key = keys(enterpriseId, `USER#${userId}`);
  const existing = await client.send(
    new GetCommand({ TableName: process.env.OPS_TABLE_NAME, Key: key }),
  );
  if (!existing.Item) throw new HttpError(404, 'User not found');
  const updated = { ...existing.Item };
  if (body.email !== undefined) updated.email = body.email.trim().toLowerCase();
  if (body.displayName !== undefined) updated.displayName = body.displayName.trim();
  if (body.role !== undefined) updated.role = body.role;
  if (body.isActive !== undefined) updated.isActive = body.isActive;
  if (body.centerId !== undefined) updated.centerId = body.centerId;
  if (body.password) updated.passwordHash = await bcrypt.hash(body.password, 10);
  await client.send(
    new PutCommand({ TableName: process.env.OPS_TABLE_NAME, Item: updated }),
  );
  return userToJson(updated);
}

async function deleteUser(enterpriseId, userId, auth) {
  if (auth.userId === userId) throw new HttpError(400, 'Cannot delete yourself');
  const key = keys(enterpriseId, `USER#${userId}`);
  const existing = await client.send(
    new GetCommand({ TableName: process.env.OPS_TABLE_NAME, Key: key }),
  );
  if (!existing.Item) throw new HttpError(404, 'User not found');
  await client.send(
    new PutCommand({
      TableName: process.env.OPS_TABLE_NAME,
      Item: { ...existing.Item, isActive: false },
    }),
  );
}

module.exports = {
  listUsers,
  createUser,
  getUserById,
  updateUser,
  deleteUser,
};
