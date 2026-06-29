const { gzipSync } = require('zlib');
const { S3Client, PutObjectCommand } = require('@aws-sdk/client-s3');
const { DynamoDBClient } = require('@aws-sdk/client-dynamodb');
const { DynamoDBDocumentClient, QueryCommand } = require('@aws-sdk/lib-dynamodb');
const {
  businessDateLabel,
  businessDayBounds,
} = require('./businessCalendar');

const s3 = new S3Client({});
const ddb = DynamoDBDocumentClient.from(new DynamoDBClient({}), {
  marshallOptions: { removeUndefinedValues: true },
});

exports.handler = async (event) => {
  // Scheduled at 23:00 IST (17:30 UTC) — export the closing IST business day.
  const date = event.date || businessDateLabel();
  const enterpriseId = process.env.ENTERPRISE_ID;
  const exportDate = date.slice(0, 10);
  const { dayStart: start, dayEnd: end } = businessDayBounds(exportDate);

  const result = await ddb.send(
    new QueryCommand({
      TableName: process.env.OPS_TABLE_NAME,
      KeyConditionExpression: 'pk = :pk AND begins_with(sk, :prefix)',
      ExpressionAttributeValues: {
        ':pk': `ENT#${enterpriseId}`,
        ':prefix': 'JOB#',
      },
    }),
  );

  const jobs = (result.Items ?? []).filter((j) => {
    const created = j.createdAt ? new Date(j.createdAt) : null;
    const completed = j.completedAt ? new Date(j.completedAt) : null;
    return (
      (created && created >= start && created < end) ||
      (completed && completed >= start && completed < end)
    );
  });

  if (jobs.length === 0) {
    return { exportDate, jobsRowCount: 0, objectKeys: [] };
  }

  const rows = jobs.map((j) => ({
    job_id: j.jobId,
    scope_id: enterpriseId,
    enterprise_id: enterpriseId,
    center_id: j.centerId,
    bay_id: j.bayId,
    vehicle_id: j.vehicleId,
    vehicle_type: j.vehicleType,
    job_type: j.jobType,
    status: j.status,
    price: j.price,
    amount_paid: j.amountPaid,
    refunded_amount: j.refundedAmount ?? 0,
    patron_id: j.patronId,
    created_at: j.createdAt,
    started_at: j.startedAt,
    completed_at: j.completedAt,
    expected_delivery_at: j.expectedDeliveryAt,
    dt: exportDate,
  }));

  const prefix = process.env.ANALYTICS_PREFIX || 'analytics';
  const stamp = new Date().toISOString().replace(/:/g, '-');
  const key = `${prefix}/scope_id=${enterpriseId}/jobs/dt=${exportDate}/part-${stamp}.jsonl.gz`;

  await s3.send(
    new PutObjectCommand({
      Bucket: process.env.ANALYTICS_BUCKET_NAME,
      Key: key,
      Body: gzipSync(Buffer.from(rows.map((r) => JSON.stringify(r)).join('\n'))),
      ContentType: 'application/gzip',
    }),
  );

  return { exportDate, jobsRowCount: rows.length, objectKeys: [key] };
};
