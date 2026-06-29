const { GetCommand, UpdateCommand } = require('@aws-sdk/lib-dynamodb');
const { client, syncQuotaTable } = require('./ddb');

function utcDateKey(date = new Date()) {
  return date.toISOString().slice(0, 10);
}

function quotaLimitForRole(role) {
  if (role === 'OWNER') {
    return Number(process.env.OWNER_SYNC_LIMIT_PER_DAY || 30);
  }
  if (role === 'SUPERVISOR') {
    return Number(process.env.SUPERVISOR_SYNC_LIMIT_PER_DAY || 20);
  }
  return 0;
}

function quotaResetsAt(date = utcDateKey()) {
  const endOfDay = new Date(`${date}T23:59:59Z`);
  return new Date(endOfDay.getTime() + 1).toISOString();
}

function quotaKeys(enterpriseId, userId, date = utcDateKey()) {
  return {
    pk: `SYNC#${enterpriseId}`,
    sk: `USER#${userId}#DATE#${date}`,
    date,
    ttl: Math.floor(new Date(`${date}T23:59:59Z`).getTime() / 1000) + 3600,
  };
}

async function reserveSyncQuota(enterpriseId, userId, role) {
  const limit = quotaLimitForRole(role);
  if (limit <= 0) {
    return { allowed: false, remaining: 0, limit: 0 };
  }

  const { pk, sk, date, ttl } = quotaKeys(enterpriseId, userId);
  try {
    const result = await client.send(
      new UpdateCommand({
        TableName: syncQuotaTable(),
        Key: { pk, sk },
        UpdateExpression:
          'SET #count = if_not_exists(#count, :zero) + :one, #role = :role, #limit = :limit, #ttl = :ttl',
        ConditionExpression: 'attribute_not_exists(#count) OR #count < :limit',
        ExpressionAttributeNames: {
          '#count': 'count',
          '#role': 'role',
          '#limit': 'limit',
          '#ttl': 'ttl',
        },
        ExpressionAttributeValues: {
          ':zero': 0,
          ':one': 1,
          ':role': role,
          ':limit': limit,
          ':ttl': ttl,
        },
        ReturnValues: 'ALL_NEW',
      }),
    );
    const count = result.Attributes?.count ?? 1;
    return {
      allowed: true,
      remaining: Math.max(0, limit - count),
      limit,
    };
  } catch (error) {
    if (error.name !== 'ConditionalCheckFailedException') {
      throw error;
    }
    return {
      allowed: false,
      remaining: 0,
      limit,
      resetsAt: quotaResetsAt(date),
    };
  }
}

/** Release a reserved slot when the Athena sync fails before a cache write. */
async function releaseSyncQuota(enterpriseId, userId) {
  const { pk, sk } = quotaKeys(enterpriseId, userId);
  try {
    await client.send(
      new UpdateCommand({
        TableName: syncQuotaTable(),
        Key: { pk, sk },
        UpdateExpression: 'SET #count = #count - :one',
        ConditionExpression: 'attribute_exists(#count) AND #count > :zero',
        ExpressionAttributeNames: { '#count': 'count' },
        ExpressionAttributeValues: { ':zero': 0, ':one': 1 },
      }),
    );
  } catch (error) {
    if (error.name !== 'ConditionalCheckFailedException') {
      throw error;
    }
  }
}

/** @deprecated Use reserveSyncQuota — kept for compatibility in tests/scripts. */
async function checkAndIncrementSyncQuota(enterpriseId, userId, role) {
  return reserveSyncQuota(enterpriseId, userId, role);
}

module.exports = {
  reserveSyncQuota,
  releaseSyncQuota,
  checkAndIncrementSyncQuota,
  quotaLimitForRole,
  quotaKeys,
};
