const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const { UpdateCommand } = require('@aws-sdk/lib-dynamodb');

const RENEWAL_WARNING_DAYS = 15;

function activationPayload(row) {
  const subscription = mapSubscription(row);
  return {
    enterpriseId: row.enterpriseId,
    name: row.name,
    apiBaseUrl: row.apiBaseUrl,
    themePreset: row.themePreset || 'golden_premium',
    logoUrl: row.logoUrl,
    awsAccountId: row.awsAccountId,
    subscription,
  };
}

function mapSubscription(row) {
  const status = row.subscriptionStatus || 'active';
  const expiresAt = row.subscriptionExpiresAt;
  let daysUntilExpiry;
  let showRenewalWarning = false;
  if (expiresAt) {
    const ms = new Date(expiresAt).getTime() - Date.now();
    daysUntilExpiry = Math.floor(ms / 86400000);
    showRenewalWarning = status === 'active' && daysUntilExpiry <= RENEWAL_WARNING_DAYS;
  }
  return {
    plan: row.subscriptionPlan || 'trial',
    status,
    expiresAt,
    daysUntilExpiry,
    showRenewalWarning,
  };
}

function ensureLicense(row) {
  const status = row.subscriptionStatus || 'active';
  if (status === 'suspended') {
    throw coded(402, 'Subscription suspended. Contact SnapView to renew.', 'LICENSE_SUSPENDED');
  }
  if (status === 'expired') {
    throw coded(402, 'Subscription expired. Contact SnapView to renew.', 'LICENSE_EXPIRED');
  }
  if (row.subscriptionExpiresAt) {
    const expired = new Date(row.subscriptionExpiresAt).getTime() < Date.now();
    if (expired && status !== 'grace') {
      throw coded(402, 'Subscription expired. Contact SnapView to renew.', 'LICENSE_EXPIRED');
    }
  }
}

function verifyEnrollmentToken(token, jwtSecret) {
  try {
    const payload = jwt.verify(token, jwtSecret, { algorithms: ['HS256'] });
    if (payload.type !== 'device_enrollment') {
      throw coded(401, 'Invalid enrollment token.', 'ENROLLMENT_INVALID');
    }
    if (!payload.enterpriseId) {
      throw coded(401, 'Invalid enrollment token.', 'ENROLLMENT_INVALID');
    }
    return payload;
  } catch (error) {
    if (error.statusCode) {
      throw error;
    }
    throw coded(401, 'Invalid or expired enrollment token.', 'ENROLLMENT_INVALID');
  }
}

async function activateFirstTime(row, installCode, doc, tableName, enterpriseId) {
  if (!installCode?.trim()) {
    return {
      statusCode: 403,
      body: {
        error: 'Install code is required for first-time activation.',
        code: 'INSTALL_CODE_REQUIRED',
      },
    };
  }
  if (!row.installCodeHash || !(await bcrypt.compare(installCode.trim(), row.installCodeHash))) {
    return {
      statusCode: 403,
      body: { error: 'Invalid install code.', code: 'INSTALL_CODE_INVALID' },
    };
  }
  await doc.send(
    new UpdateCommand({
      TableName: tableName,
      Key: { enterpriseId },
      UpdateExpression: 'SET activatedAt = :now REMOVE installCodeHash',
      ExpressionAttributeValues: { ':now': new Date().toISOString() },
    }),
  );
  row.activatedAt = new Date().toISOString();
  row.installCodeHash = null;
  return null;
}

function coded(statusCode, message, code) {
  const error = new Error(message);
  error.statusCode = statusCode;
  error.code = code;
  return error;
}

function json(statusCode, body) {
  return {
    statusCode,
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  };
}

module.exports = {
  RENEWAL_WARNING_DAYS,
  activationPayload,
  mapSubscription,
  ensureLicense,
  verifyEnrollmentToken,
  activateFirstTime,
  coded,
  json,
};
