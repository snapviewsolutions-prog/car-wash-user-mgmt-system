const { S3Client, DeleteObjectCommand } = require('@aws-sdk/client-s3');
const { QueryCommand, DeleteCommand } = require('@aws-sdk/lib-dynamodb');
const { DynamoDBDocumentClient } = require('@aws-sdk/lib-dynamodb');
const { DynamoDBClient } = require('@aws-sdk/client-dynamodb');

const ddb = DynamoDBDocumentClient.from(new DynamoDBClient({}), {
  marshallOptions: { removeUndefinedValues: true },
});
const s3 = new S3Client({});

const WINDOW_DAYS = 7;
const MAX_BYTES = 50 * 1024 * 1024;

exports.handler = async (event) => {
  for (const record of event.Records ?? []) {
    const { enterpriseId, vehicleId } = JSON.parse(record.body);
    await purgeVehicle(enterpriseId, vehicleId);
  }
};

async function purgeVehicle(enterpriseId, vehicleId) {
  const windowStart = new Date(Date.now() - WINDOW_DAYS * 86400000).toISOString();
  const latestJobId = await findLatestJobId(enterpriseId, vehicleId);
  if (!latestJobId) return;

  const images = await listAllVehicleImages(enterpriseId, vehicleId);
  const candidates = selectPurgeCandidates(images, latestJobId, windowStart);

  for (const img of candidates) {
    try {
      await s3.send(
        new DeleteObjectCommand({
          Bucket: process.env.MEDIA_BUCKET_NAME,
          Key: img.storageKey,
        }),
      );
    } catch {
      // ignore missing blob
    }
    await ddb.send(
      new DeleteCommand({
        TableName: process.env.OPS_TABLE_NAME,
        Key: { pk: `ENT#${enterpriseId}`, sk: `IMAGE#${img.imageId}` },
      }),
    );
  }
}

async function findLatestJobId(enterpriseId, vehicleId) {
  const jobs = [];
  let lastKey;
  do {
    const result = await ddb.send(
      new QueryCommand({
        TableName: process.env.OPS_TABLE_NAME,
        KeyConditionExpression: 'pk = :pk AND begins_with(sk, :prefix)',
        ExpressionAttributeValues: {
          ':pk': `ENT#${enterpriseId}`,
          ':prefix': 'JOB#',
        },
        ExclusiveStartKey: lastKey,
      }),
    );
    jobs.push(...(result.Items ?? []).filter((job) => job.vehicleId === vehicleId));
    lastKey = result.LastEvaluatedKey;
  } while (lastKey);

  if (jobs.length === 0) return null;
  jobs.sort((a, b) => (b.createdAt || '').localeCompare(a.createdAt || ''));
  return jobs[0].jobId;
}

async function listAllVehicleImages(enterpriseId, vehicleId) {
  const images = [];
  let lastKey;
  const pk = `ENT#${enterpriseId}#VEHICLE#${vehicleId}`;

  do {
    const result = await ddb.send(
      new QueryCommand({
        TableName: process.env.OPS_TABLE_NAME,
        IndexName: 'Gsi2VehicleImages',
        KeyConditionExpression: 'gsi2pk = :pk',
        ExpressionAttributeValues: { ':pk': pk },
        ExclusiveStartKey: lastKey,
      }),
    );
    images.push(...(result.Items ?? []));
    lastKey = result.LastEvaluatedKey;
  } while (lastKey);

  return images.sort((a, b) => a.createdAt.localeCompare(b.createdAt));
}

function selectPurgeCandidates(images, latestJobId, windowStart) {
  const candidates = [];
  const keepers = [];

  for (const img of images) {
    if (img.jobId !== latestJobId || img.createdAt < windowStart) {
      candidates.push(img);
    } else {
      keepers.push(img);
    }
  }

  let remainingBytes = keepers.reduce((sum, img) => sum + (img.byteSize || 0), 0);
  for (const keeper of keepers) {
    if (remainingBytes <= MAX_BYTES) break;
    candidates.push(keeper);
    remainingBytes -= keeper.byteSize || 0;
  }

  return candidates;
}
