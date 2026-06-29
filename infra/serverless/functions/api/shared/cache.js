const { GetCommand, PutCommand, DeleteCommand } = require('@aws-sdk/lib-dynamodb');
const crypto = require('crypto');
const { client, cacheTable } = require('./ddb');

function cacheKey(enterpriseId, namespace, payload) {
  const hash = crypto
    .createHash('sha256')
    .update(JSON.stringify(payload))
    .digest('hex');
  return `CACHE#${enterpriseId}#${namespace}#${hash}`;
}

function readCacheItem(result) {
  if (!result.Item) return null;
  let data;
  try {
    data = JSON.parse(result.Item.payload);
  } catch (error) {
    console.warn('Ignoring corrupt analytics cache entry', error);
    return null;
  }
  return {
    data,
    expiresAt: result.Item.ttl
      ? new Date(result.Item.ttl * 1000).toISOString()
      : null,
    expired: Boolean(
      result.Item.ttl && result.Item.ttl < Math.floor(Date.now() / 1000),
    ),
  };
}

async function getCached(enterpriseId, namespace, payload) {
  const key = cacheKey(enterpriseId, namespace, payload);
  const result = await client.send(
    new GetCommand({ TableName: cacheTable(), Key: { cacheKey: key } }),
  );
  const item = readCacheItem(result);
  if (!item || item.expired) return null;
  return { data: item.data, expiresAt: item.expiresAt };
}

/** Returns cache even past TTL (DynamoDB may still hold the row until TTL sweeper runs). */
async function getStaleCached(enterpriseId, namespace, payload) {
  const key = cacheKey(enterpriseId, namespace, payload);
  const result = await client.send(
    new GetCommand({ TableName: cacheTable(), Key: { cacheKey: key } }),
  );
  const item = readCacheItem(result);
  if (!item) return null;
  return { data: item.data, expiresAt: item.expiresAt, expired: item.expired };
}

async function putCache(enterpriseId, namespace, payload, data) {
  const ttlSeconds = Number(process.env.CACHE_TTL_SECONDS || 1800);
  const ttl = Math.floor(Date.now() / 1000) + ttlSeconds;
  const key = cacheKey(enterpriseId, namespace, payload);
  await client.send(
    new PutCommand({
      TableName: cacheTable(),
      Item: {
        cacheKey: key,
        payload: JSON.stringify(data),
        createdAt: new Date().toISOString(),
        ttl,
      },
    }),
  );
  return { expiresAt: new Date(ttl * 1000).toISOString() };
}

async function invalidateEnterpriseCache(enterpriseId, namespacePrefix) {
  // Phase 4: scan prefix invalidation — for now no-op (TTL handles expiry)
  void enterpriseId;
  void namespacePrefix;
}

module.exports = {
  getCached,
  getStaleCached,
  putCache,
  invalidateEnterpriseCache,
  cacheKey,
};
