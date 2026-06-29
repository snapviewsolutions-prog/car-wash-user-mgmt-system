const { DynamoDBClient } = require('@aws-sdk/client-dynamodb');
const { DynamoDBDocumentClient } = require('@aws-sdk/lib-dynamodb');

const client = DynamoDBDocumentClient.from(new DynamoDBClient({}), {
  marshallOptions: { removeUndefinedValues: true },
});

function entPk(enterpriseId) {
  return `ENT#${enterpriseId}`;
}

function keys(enterpriseId, sk) {
  return { pk: entPk(enterpriseId), sk };
}

function centerIdFromItem(item) {
  if (item.centerId) {
    return item.centerId;
  }
  const sk = item.sk;
  if (typeof sk === 'string' && sk.startsWith('CENTER#')) {
    return sk.slice('CENTER#'.length);
  }
  return null;
}

module.exports = {
  client,
  entPk,
  keys,
  centerIdFromItem,
  opsTable: () => process.env.OPS_TABLE_NAME,
  cacheTable: () => process.env.CACHE_TABLE_NAME,
  syncQuotaTable: () => process.env.SYNC_QUOTA_TABLE_NAME,
};
