#!/usr/bin/env node
/**
 * Seed enterprise META, center, bay, and owner user.
 *
 * Usage:
 *   node scripts/seed-enterprise.js \
 *     --table carwash-ops-khalidco-prod \
 *     --enterprise-id KhalidCoCarwash \
 *     --owner-email owner@example.com \
 *     --owner-password "ChangeMe123!"
 */
const bcrypt = require('bcryptjs');
const { DynamoDBClient } = require('@aws-sdk/client-dynamodb');
const { DynamoDBDocumentClient, PutCommand } = require('@aws-sdk/lib-dynamodb');

function arg(name, fallback) {
  const i = process.argv.indexOf(name);
  return i >= 0 ? process.argv[i + 1] : fallback;
}

async function main() {
  const table = arg('--table');
  const enterpriseId = arg('--enterprise-id');
  const enterpriseName = arg('--name', enterpriseId);
  const ownerEmail = arg('--owner-email', 'owner@example.com').toLowerCase();
  const ownerPassword = arg('--owner-password', 'ChangeMe123!');
  const ownerDisplayName = arg('--owner-name', 'Owner');

  if (!table || !enterpriseId) {
    console.error('Required: --table --enterprise-id');
    process.exit(1);
  }

  const ddb = DynamoDBDocumentClient.from(new DynamoDBClient({}));
  const now = new Date().toISOString();
  const centerId = `${enterpriseId}-center-${Date.now()}`;
  const bayId = `${enterpriseId}-bay-${Date.now()}`;
  const userId = `${enterpriseId}-user-${Date.now()}`;
  const passwordHash = await bcrypt.hash(ownerPassword, 10);
  const expires = new Date(Date.now() + 30 * 86400000).toISOString();

  const items = [
    {
      pk: `ENT#${enterpriseId}`,
      sk: 'META',
      entityType: 'enterprise',
      enterpriseId,
      name: enterpriseName,
      subscriptionPlan: 'trial',
      subscriptionStatus: 'active',
      subscriptionExpiresAt: expires,
      supervisorAnalyticsEnabled: true,
      supervisorFinancialAccessEnabled: false,
      createdAt: now,
    },
    {
      pk: `ENT#${enterpriseId}`,
      sk: `CENTER#${centerId}`,
      entityType: 'center',
      centerId,
      enterpriseId,
      name: 'Main Center',
      createdAt: now,
    },
    {
      pk: `ENT#${enterpriseId}`,
      sk: `BAY#${bayId}`,
      entityType: 'bay',
      bayId,
      centerId,
      enterpriseId,
      label: 'Bay 1',
      isActive: true,
      createdAt: now,
    },
    {
      pk: `ENT#${enterpriseId}`,
      sk: `USER#${userId}`,
      entityType: 'user',
      userId,
      enterpriseId,
      email: ownerEmail,
      displayName: ownerDisplayName,
      passwordHash,
      role: 'OWNER',
      isActive: true,
      createdAt: now,
    },
  ];

  for (const item of items) {
    await ddb.send(new PutCommand({ TableName: table, Item: item }));
  }

  console.log(`Seeded ${enterpriseId} into ${table}`);
  console.log(`Owner: ${ownerEmail} / ${ownerPassword}`);
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
