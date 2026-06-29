const { randomUUID } = require('crypto');
const {
  S3Client,
  PutObjectCommand,
  GetObjectCommand,
  DeleteObjectCommand,
} = require('@aws-sdk/client-s3');
const { getSignedUrl } = require('@aws-sdk/s3-request-presigner');
const { SQSClient, SendMessageCommand } = require('@aws-sdk/client-sqs');
const {
  GetCommand,
  PutCommand,
  QueryCommand,
  DeleteCommand,
} = require('@aws-sdk/lib-dynamodb');
const { client, keys } = require('../shared/ddb');
const { HttpError } = require('../shared/http');
const { getJob } = require('./jobsService');

const s3 = new S3Client({});
const sqs = new SQSClient({});

function mediaBucket() {
  return process.env.MEDIA_BUCKET_NAME;
}

async function enqueuePurge(enterpriseId, vehicleId) {
  if (!process.env.PURGE_QUEUE_URL) return;
  await sqs.send(
    new SendMessageCommand({
      QueueUrl: process.env.PURGE_QUEUE_URL,
      MessageBody: JSON.stringify({ enterpriseId, vehicleId }),
    }),
  );
}

async function getJobRecord(enterpriseId, jobId) {
  const result = await client.send(
    new GetCommand({
      TableName: process.env.OPS_TABLE_NAME,
      Key: keys(enterpriseId, `JOB#${jobId}`),
    }),
  );
  if (!result.Item) throw new HttpError(404, 'Job not found');
  return result.Item;
}

async function presignUpload(enterpriseId, jobId, body) {
  const job = await getJobRecord(enterpriseId, jobId);
  if (job.status === 'Completed') {
    throw new HttpError(400, 'Cannot upload images to completed job');
  }
  const imageId = randomUUID();
  const storageKey = `${enterpriseId}/jobs/${jobId}/${imageId}`;
  const contentType = body.contentType || 'image/webp';
  const uploadUrl = await getSignedUrl(
    s3,
    new PutObjectCommand({
      Bucket: mediaBucket(),
      Key: storageKey,
      ContentType: contentType,
    }),
    { expiresIn: 900 },
  );
  return { imageId, uploadUrl, storageKey, contentType, jobId };
}

async function completeUpload(enterpriseId, jobId, imageId, body, auth) {
  const job = await getJobRecord(enterpriseId, jobId);
  if (job.status === 'Completed') {
    throw new HttpError(400, 'Cannot upload images to completed job');
  }
  const storageKey = body.storageKey || `${enterpriseId}/jobs/${jobId}/${imageId}`;
  const createdAt = new Date().toISOString();
  const item = {
    ...keys(enterpriseId, `IMAGE#${imageId}`),
    entityType: 'image',
    imageId,
    jobId,
    enterpriseId,
    vehicleId: job.vehicleId,
    storageKey,
    segment: body.segment || 'unknown',
    byteSize: Number(body.byteSize || 0),
    contentType: body.contentType || 'image/webp',
    processingStatus: 'stored',
    createdAt,
    gsi2pk: `ENT#${enterpriseId}#VEHICLE#${job.vehicleId}`,
    gsi2sk: `${createdAt}#${imageId}`,
  };
  await client.send(
    new PutCommand({ TableName: process.env.OPS_TABLE_NAME, Item: item }),
  );
  await enqueuePurge(enterpriseId, job.vehicleId);
  return {
    imageId,
    jobId,
    enterpriseId,
    vehicleId: job.vehicleId,
    storageKey,
    segment: item.segment,
    byteSize: item.byteSize,
    contentType: item.contentType,
    processingStatus: 'stored',
    createdAt,
  };
}

async function uploadBase64(enterpriseId, jobId, body) {
  const job = await getJobRecord(enterpriseId, jobId);
  if (job.status === 'Completed') {
    throw new HttpError(400, 'Cannot upload images to completed job');
  }
  if (!body.contentBase64) throw new HttpError(400, 'contentBase64 is required');
  const bytes = Buffer.from(body.contentBase64, 'base64');
  const imageId = randomUUID();
  const storageKey = `${enterpriseId}/jobs/${jobId}/${imageId}`;
  const contentType = body.contentType || 'image/jpeg';
  await s3.send(
    new PutObjectCommand({
      Bucket: mediaBucket(),
      Key: storageKey,
      Body: bytes,
      ContentType: contentType,
    }),
  );
  return completeUpload(enterpriseId, jobId, imageId, {
    storageKey,
    segment: body.segment,
    byteSize: bytes.length,
    contentType,
  });
}

async function listJobImages(enterpriseId, jobId) {
  const result = await client.send(
    new QueryCommand({
      TableName: process.env.OPS_TABLE_NAME,
      KeyConditionExpression: 'pk = :pk AND begins_with(sk, :prefix)',
      FilterExpression: 'jobId = :jobId',
      ExpressionAttributeValues: {
        ':pk': keys(enterpriseId, '').pk,
        ':prefix': 'IMAGE#',
        ':jobId': jobId,
      },
    }),
  );
  return (result.Items ?? []).map((img) => ({
    imageId: img.imageId,
    jobId: img.jobId,
    vehicleId: img.vehicleId,
    segment: img.segment,
    byteSize: img.byteSize,
    contentType: img.contentType,
    createdAt: img.createdAt,
  }));
}

async function getImageContent(enterpriseId, jobId, imageId) {
  const result = await client.send(
    new GetCommand({
      TableName: process.env.OPS_TABLE_NAME,
      Key: keys(enterpriseId, `IMAGE#${imageId}`),
    }),
  );
  if (!result.Item || result.Item.jobId !== jobId) {
    throw new HttpError(404, 'Image not found');
  }
  const obj = await s3.send(
    new GetObjectCommand({
      Bucket: mediaBucket(),
      Key: result.Item.storageKey,
    }),
  );
  const bytes = Buffer.from(await obj.Body.transformToByteArray());
  return {
    imageId,
    jobId,
    contentType: result.Item.contentType,
    byteSize: bytes.length,
    contentBase64: bytes.toString('base64'),
  };
}

async function getDownloadUrl(enterpriseId, jobId, imageId) {
  const result = await client.send(
    new GetCommand({
      TableName: process.env.OPS_TABLE_NAME,
      Key: keys(enterpriseId, `IMAGE#${imageId}`),
    }),
  );
  if (!result.Item || result.Item.jobId !== jobId) {
    throw new HttpError(404, 'Image not found');
  }
  const downloadUrl = await getSignedUrl(
    s3,
    new GetObjectCommand({
      Bucket: mediaBucket(),
      Key: result.Item.storageKey,
    }),
    { expiresIn: 900 },
  );
  return {
    downloadUrl,
    expiresIn: 900,
    contentType: result.Item.contentType,
  };
}

module.exports = {
  presignUpload,
  completeUpload,
  uploadBase64,
  listJobImages,
  getImageContent,
  getDownloadUrl,
  enqueuePurge,
};
