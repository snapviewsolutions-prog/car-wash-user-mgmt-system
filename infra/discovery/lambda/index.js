const { DynamoDBClient } = require('@aws-sdk/client-dynamodb');
const { DynamoDBDocumentClient, GetCommand } = require('@aws-sdk/lib-dynamodb');
const {
  activationPayload,
  ensureLicense,
  verifyEnrollmentToken,
  activateFirstTime,
  coded,
  json,
} = require('./lib');
const { getJwtSecret } = require('./secrets');

const tableName = process.env.TABLE_NAME;
const doc = DynamoDBDocumentClient.from(new DynamoDBClient({}));

exports.handler = async (event) => {
  const path = event.requestContext?.http?.path || event.path || '';
  const method = event.requestContext?.http?.method || event.httpMethod || 'GET';

  try {
    if (method === 'GET' && (path.endsWith('/health') || path === '/health')) {
      return json(200, { status: 'ok', service: 'discovery' });
    }

    let body = {};
    try {
      body = event.body ? JSON.parse(event.body) : {};
    } catch {
      return json(400, { error: 'Invalid JSON body' });
    }

    if (path.endsWith('/discovery/activate') || path.endsWith('/activate')) {
      return await activate(body);
    }
    if (path.endsWith('/discovery/resolve') || path.endsWith('/resolve')) {
      return await resolve(body);
    }
    if (path.endsWith('/discovery/verify-enrollment') || path.endsWith('/verify-enrollment')) {
      return await verifyEnrollment(body);
    }
    return json(404, { error: 'Not found' });
  } catch (error) {
    return json(error.statusCode || 500, {
      error: error.message || 'Internal error',
      code: error.code,
    });
  }
};

async function activate({ enterpriseId, installCode }) {
  if (!enterpriseId?.trim()) {
    return json(400, { error: 'enterpriseId is required' });
  }
  const id = enterpriseId.trim();
  const row = await loadRow(id);
  if (!row) {
    return json(404, { error: 'Enterprise not found', code: 'ENTERPRISE_NOT_FOUND' });
  }

  if (!row.activatedAt) {
    const blocked = await activateFirstTime(row, installCode, doc, tableName, id);
    if (blocked) {
      return json(blocked.statusCode, blocked.body);
    }
  }

  ensureLicense(row);
  return json(200, activationPayload(row));
}

async function resolve({ enterpriseId }) {
  if (!enterpriseId?.trim()) {
    return json(400, { error: 'enterpriseId is required' });
  }
  const row = await loadRow(enterpriseId.trim());
  if (!row) {
    return json(404, { error: 'Enterprise not found', code: 'ENTERPRISE_NOT_FOUND' });
  }
  if (!row.activatedAt) {
    return json(403, {
      error: 'Enterprise is not activated yet. Use install code or scan owner QR.',
      code: 'NOT_ACTIVATED',
    });
  }
  ensureLicense(row);
  return json(200, activationPayload(row));
}

async function verifyEnrollment({ token }) {
  if (!token?.trim()) {
    return json(400, { error: 'token is required' });
  }
  const payload = verifyEnrollmentToken(token.trim(), await getJwtSecret());
  return resolve({ enterpriseId: payload.enterpriseId });
}

async function loadRow(enterpriseId) {
  const result = await doc.send(
    new GetCommand({ TableName: tableName, Key: { enterpriseId } }),
  );
  return result.Item || null;
}
