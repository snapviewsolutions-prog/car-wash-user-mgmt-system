#!/usr/bin/env node
/**
 * Reset daily Athena sync quota for one user or an entire enterprise.
 *
 * Usage:
 *   node scripts/reset-sync-quota.js \
 *     --table carwash-sync-quota-khalidco-prod \
 *     --enterprise-id KhalidCoCarwash \
 *     --user-id KhalidCoCarwash-user-123
 *
 * Reset all users for today:
 *   node scripts/reset-sync-quota.js \
 *     --table carwash-sync-quota-khalidco-prod \
 *     --enterprise-id KhalidCoCarwash \
 *     --all-users
 */
const { DynamoDBClient } = require('@aws-sdk/client-dynamodb');
const {
  DynamoDBDocumentClient,
  ScanCommand,
  DeleteCommand,
} = require('@aws-sdk/lib-dynamodb');

function arg(name, fallback) {
  const i = process.argv.indexOf(name);
  return i >= 0 ? process.argv[i + 1] : fallback;
}

function utcDateKey(date = new Date()) {
  return date.toISOString().slice(0, 10);
}

async function main() {
  const table = arg('--table');
  const enterpriseId = arg('--enterprise-id');
  const userId = arg('--user-id');
  const allUsers = process.argv.includes('--all-users');
  const date = arg('--date', utcDateKey());

  if (!table || !enterpriseId) {
    console.error('Required: --table --enterprise-id');
    console.error('Also pass --user-id <id> or --all-users');
    process.exit(1);
  }
  if (!userId && !allUsers) {
    console.error('Pass --user-id <id> or --all-users');
    process.exit(1);
  }

  const ddb = DynamoDBDocumentClient.from(new DynamoDBClient({}));
  const pk = `SYNC#${enterpriseId}`;

  if (userId) {
    const sk = `USER#${userId}#DATE#${date}`;
    await ddb.send(new DeleteCommand({ TableName: table, Key: { pk, sk } }));
    console.log(`Deleted quota row pk=${pk} sk=${sk}`);
    return;
  }

  let deleted = 0;
  let lastKey;
  do {
    const scan = await ddb.send(
      new ScanCommand({
        TableName: table,
        FilterExpression: 'pk = :pk AND begins_with(sk, :prefix)',
        ExpressionAttributeValues: {
          ':pk': pk,
          ':prefix': 'USER#',
        },
        ExclusiveStartKey: lastKey,
      }),
    );
    for (const item of scan.Items ?? []) {
      const sk = item.sk;
      if (!sk || !sk.endsWith(`#DATE#${date}`)) continue;
      await ddb.send(new DeleteCommand({ TableName: table, Key: { pk, sk } }));
      deleted += 1;
      console.log(`Deleted ${sk}`);
    }
    lastKey = scan.LastEvaluatedKey;
  } while (lastKey);

  console.log(`Reset complete (${deleted} row(s) for ${date}).`);
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
