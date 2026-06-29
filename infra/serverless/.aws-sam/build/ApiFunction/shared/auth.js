const { verifyAccessToken } = require('./jwt');
const { HttpError } = require('./http');
const { GetCommand } = require('@aws-sdk/lib-dynamodb');
const { client, keys } = require('./ddb');

async function authenticate(event) {
  const header = event.headers?.authorization || event.headers?.Authorization || '';
  const match = /^Bearer\s+(.+)$/i.exec(header);
  if (!match) throw new HttpError(401, 'Missing or invalid Authorization header');
  try {
    const claims = await verifyAccessToken(match[1]);
    return {
      userId: claims.userId,
      enterpriseId: claims.enterpriseId,
      role: claims.role,
      centerId: claims.centerId ?? null,
    };
  } catch {
    throw new HttpError(401, 'Invalid or expired token.');
  }
}

function requireRoles(auth, ...roles) {
  if (!roles.includes(auth.role)) {
    throw new HttpError(403, 'Insufficient permissions');
  }
}

async function getEnterpriseMeta(enterpriseId) {
  const result = await client.send(
    new GetCommand({
      TableName: process.env.OPS_TABLE_NAME,
      Key: keys(enterpriseId, 'META'),
    }),
  );
  return result.Item ?? null;
}

async function ensureLicenseActive(enterpriseId) {
  const meta = await getEnterpriseMeta(enterpriseId);
  if (!meta) throw new HttpError(404, 'Enterprise not found');
  const status = meta.subscriptionStatus || 'active';
  if (status === 'suspended') throw new HttpError(403, 'Subscription suspended');
  if (status === 'expired') throw new HttpError(403, 'Subscription expired');
  if (meta.subscriptionExpiresAt) {
    const exp = new Date(meta.subscriptionExpiresAt);
    if (exp < new Date() && status !== 'grace') {
      throw new HttpError(403, 'Subscription expired');
    }
  }
  return meta;
}

module.exports = { authenticate, requireRoles, getEnterpriseMeta, ensureLicenseActive };
