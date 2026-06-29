const { GetCommand, QueryCommand, PutCommand } = require('@aws-sdk/lib-dynamodb');
const { client, keys, centerIdFromItem } = require('../shared/ddb');
const { signEnrollmentToken } = require('../shared/jwt');
const { HttpError } = require('../shared/http');
const { getCached, putCache } = require('../shared/cache');

async function listCentersWithBays(enterpriseId) {
  const result = await client.send(
    new QueryCommand({
      TableName: process.env.OPS_TABLE_NAME,
      KeyConditionExpression: 'pk = :pk',
      ExpressionAttributeValues: { ':pk': keys(enterpriseId, '').pk },
    }),
  );
  const items = result.Items ?? [];
  const centers = items
    .filter((i) => i.sk?.startsWith('CENTER#'))
    .map((c) => ({
      centerId: centerIdFromItem(c),
      name: c.name,
      bays: items
        .filter((b) => b.sk?.startsWith('BAY#') && b.centerId === c.centerId)
        .map((b) => ({
          bayId: b.bayId,
          label: b.label,
          isActive: b.isActive !== false,
        })),
    }));
  return centers;
}

function subscriptionFromMeta(meta) {
  const expiresAt = meta.subscriptionExpiresAt ?? null;
  let daysUntilExpiry = null;
  let showRenewalWarning = false;
  if (expiresAt) {
    const diff = Math.ceil(
      (new Date(expiresAt).getTime() - Date.now()) / (86400000),
    );
    daysUntilExpiry = diff;
    showRenewalWarning =
      (meta.subscriptionStatus || 'active') === 'active' && diff <= 15 && diff >= 0;
  }
  return {
    plan: meta.subscriptionPlan || 'trial',
    status: meta.subscriptionStatus || 'active',
    expiresAt,
    daysUntilExpiry,
    showRenewalWarning,
  };
}

async function bootstrap(enterpriseId) {
  const cached = await getCached(enterpriseId, 'bootstrap', { enterpriseId });
  if (cached) {
    return { data: cached.data, cacheHit: true, expiresAt: cached.expiresAt };
  }
  const result = await client.send(
    new GetCommand({
      TableName: process.env.OPS_TABLE_NAME,
      Key: keys(enterpriseId, 'META'),
    }),
  );
  const meta = result.Item;
  if (!meta) throw new HttpError(404, 'Enterprise not found');
  const centers = await listCentersWithBays(enterpriseId);
  const data = {
    enterpriseId: meta.enterpriseId,
    name: meta.name,
    featureFlags: {
      analytics: true,
      jobs: true,
      imageUpload: true,
    },
    analyticsSettings: {
      supervisorAnalyticsEnabled: meta.supervisorAnalyticsEnabled !== false,
      supervisorFinancialAccessEnabled:
        meta.supervisorFinancialAccessEnabled === true,
    },
    centers,
    subscription: subscriptionFromMeta(meta),
  };
  const { expiresAt } = await putCache(enterpriseId, 'bootstrap', { enterpriseId }, data);
  return { data, cacheHit: false, expiresAt };
}

async function updateAnalyticsSettings(enterpriseId, body) {
  const result = await client.send(
    new GetCommand({
      TableName: process.env.OPS_TABLE_NAME,
      Key: keys(enterpriseId, 'META'),
    }),
  );
  const meta = result.Item;
  if (!meta) throw new HttpError(404, 'Enterprise not found');
  const updated = {
    ...meta,
    supervisorAnalyticsEnabled:
      body.supervisorAnalyticsEnabled ?? meta.supervisorAnalyticsEnabled,
    supervisorFinancialAccessEnabled:
      body.supervisorFinancialAccessEnabled ??
      meta.supervisorFinancialAccessEnabled,
  };
  await client.send(
    new PutCommand({ TableName: process.env.OPS_TABLE_NAME, Item: updated }),
  );
  return {
    supervisorAnalyticsEnabled: updated.supervisorAnalyticsEnabled !== false,
    supervisorFinancialAccessEnabled:
      updated.supervisorFinancialAccessEnabled === true,
  };
}

async function deviceEnrollment(enterpriseId, apiBaseUrl) {
  const exp = Math.floor(Date.now() / 1000) + 86400;
  const token = await signEnrollmentToken({
    type: 'device_enrollment',
    enterpriseId,
    apiBaseUrl,
  });
  const expiresAt = new Date(exp * 1000).toISOString();
  const qrPayload = JSON.stringify({
    v: 1,
    type: 'device_enrollment',
    enterpriseId,
    apiBaseUrl,
    token,
    exp,
  });
  return { qrPayload, expiresAt, enterpriseId, apiBaseUrl };
}

module.exports = { bootstrap, updateAnalyticsSettings, deviceEnrollment, listCentersWithBays };
