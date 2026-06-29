const bcrypt = require('bcryptjs');
const { GetCommand, PutCommand, QueryCommand, ScanCommand } = require('@aws-sdk/lib-dynamodb');
const { client, keys } = require('../shared/ddb');
const {
  signAccessToken,
  signRefreshToken,
  verifyRefreshToken,
} = require('../shared/jwt');
const { HttpError } = require('../shared/http');
const { ensureLicenseActive } = require('../shared/auth');

function userToJson(item) {
  return {
    userId: item.userId,
    enterpriseId: item.enterpriseId,
    email: item.email,
    displayName: item.displayName,
    role: item.role,
    centerId: item.centerId ?? null,
    isActive: item.isActive !== false,
  };
}

async function findUserByEmail(enterpriseId, email) {
  const normalized = email.trim().toLowerCase();
  const result = await client.send(
    new QueryCommand({
      TableName: process.env.OPS_TABLE_NAME,
      KeyConditionExpression: 'pk = :pk AND begins_with(sk, :prefix)',
      FilterExpression: 'email = :email',
      ExpressionAttributeValues: {
        ':pk': keys(enterpriseId, '').pk,
        ':prefix': 'USER#',
        ':email': normalized,
      },
    }),
  );
  return result.Items?.[0] ?? null;
}

async function getUser(enterpriseId, userId) {
  const result = await client.send(
    new GetCommand({
      TableName: process.env.OPS_TABLE_NAME,
      Key: keys(enterpriseId, `USER#${userId}`),
    }),
  );
  return result.Item ?? null;
}

async function login(body) {
  const { enterpriseId, email, password } = body;
  if (!enterpriseId || !email || !password) {
    throw new HttpError(400, 'enterpriseId, email, and password are required');
  }
  await ensureLicenseActive(enterpriseId);
  const user = await findUserByEmail(enterpriseId, email);
  if (!user || user.isActive === false) {
    throw new HttpError(401, 'Invalid email or password.');
  }
  const ok = await bcrypt.compare(password, user.passwordHash);
  if (!ok) throw new HttpError(401, 'Invalid email or password.');

  const accessToken = await signAccessToken({
    userId: user.userId,
    enterpriseId: user.enterpriseId,
    role: user.role,
    centerId: user.centerId ?? undefined,
  });
  const refreshToken = await signRefreshToken(user.userId);
  return {
    accessToken,
    refreshToken,
    user: userToJson(user),
  };
}

async function refresh(body) {
  const { refreshToken } = body;
  if (!refreshToken) throw new HttpError(400, 'refreshToken is required');
  let claims;
  try {
    claims = await verifyRefreshToken(refreshToken);
  } catch {
    throw new HttpError(401, 'Invalid or expired token.');
  }
  const enterpriseId = process.env.ENTERPRISE_ID;
  const user = await getUser(enterpriseId, claims.userId);
  if (!user || user.isActive === false) {
    throw new HttpError(401, 'Invalid or expired token.');
  }
  await ensureLicenseActive(enterpriseId);
  const accessToken = await signAccessToken({
    userId: user.userId,
    enterpriseId: user.enterpriseId,
    role: user.role,
    centerId: user.centerId ?? undefined,
  });
  const newRefresh = await signRefreshToken(user.userId);
  return { accessToken, refreshToken: newRefresh };
}

async function me(auth) {
  await ensureLicenseActive(auth.enterpriseId);
  const user = await getUser(auth.enterpriseId, auth.userId);
  if (!user || user.isActive === false) {
    throw new HttpError(401, 'Invalid or expired token.');
  }
  return userToJson(user);
}

module.exports = { login, refresh, me, getUser, findUserByEmail, userToJson };
