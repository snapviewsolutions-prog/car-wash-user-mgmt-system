import { DynamoDBClient, GetItemCommand } from '@aws-sdk/client-dynamodb';
import { unmarshall } from '@aws-sdk/util-dynamodb';
import type { APIGatewayProxyEventV2, APIGatewayProxyResultV2 } from 'aws-lambda';
import { normalizeTenantCode } from './normalize.ts';

function featureFlags(item: TenantRecord) {
  return {
    analyzePlateEnabled: item.analyzePlateEnabled === true,
    analyzeBodyEnabled: item.analyzeBodyEnabled === true,
  };
}

const TABLE_NAME = process.env.TABLE_NAME ?? '';
const CORS_ORIGIN = process.env.CORS_ALLOW_ORIGIN ?? '*';

interface TenantRecord {
  tenantCode: string;
  tenantId?: string;
  apiBaseUrl: string;
  cognitoUserPoolId: string;
  cognitoClientId: string;
  cognitoRegion: string;
  status: 'ACTIVE' | 'SUSPENDED';
  analyzePlateEnabled?: boolean;
  analyzeBodyEnabled?: boolean;
}

function corsHeaders(): Record<string, string> {
  return {
    'Content-Type': 'application/json',
    'Access-Control-Allow-Origin': CORS_ORIGIN,
    'Access-Control-Allow-Headers': 'Content-Type',
    'Access-Control-Allow-Methods': 'POST,OPTIONS',
  };
}

function jsonResponse(statusCode: number, body: unknown): APIGatewayProxyResultV2 {
  return {
    statusCode,
    headers: corsHeaders(),
    body: JSON.stringify(body),
  };
}

function parseBody(event: APIGatewayProxyEventV2): { tenantCode?: unknown } {
  if (!event.body) return {};
  const raw = event.isBase64Encoded
    ? Buffer.from(event.body, 'base64').toString('utf8')
    : event.body;
  return JSON.parse(raw) as { tenantCode?: unknown };
}

export const handler = async (event: APIGatewayProxyEventV2): Promise<APIGatewayProxyResultV2> => {
  const method = event.requestContext.http.method;

  if (method === 'OPTIONS') {
    return { statusCode: 204, headers: corsHeaders(), body: '' };
  }

  if (method !== 'POST') {
    return jsonResponse(405, { code: 'METHOD_NOT_ALLOWED', message: 'Use POST /resolve' });
  }

  let body: { tenantCode?: unknown };
  try {
    body = parseBody(event);
  } catch {
    return jsonResponse(400, { code: 'BAD_REQUEST', message: 'Invalid JSON body' });
  }

  if (typeof body.tenantCode !== 'string' || !body.tenantCode.trim()) {
    return jsonResponse(400, { code: 'BAD_REQUEST', message: 'tenantCode is required' });
  }

  const tenantCode = normalizeTenantCode(body.tenantCode);
  if (tenantCode.length < 2 || tenantCode.length > 64) {
    return jsonResponse(400, { code: 'BAD_REQUEST', message: 'tenantCode format is invalid' });
  }

  if (!TABLE_NAME) {
    return jsonResponse(500, { code: 'SERVER_ERROR', message: 'TABLE_NAME is not configured' });
  }

  const client = new DynamoDBClient({});
  const result = await client.send(
    new GetItemCommand({
      TableName: TABLE_NAME,
      Key: { tenantCode: { S: tenantCode } },
    }),
  );

  if (!result.Item) {
    return jsonResponse(404, { code: 'TENANT_NOT_FOUND', message: 'No tenant matches that code' });
  }

  const item = unmarshall(result.Item) as TenantRecord;

  if (item.status !== 'ACTIVE') {
    return jsonResponse(404, { code: 'TENANT_NOT_FOUND', message: 'Tenant is not active' });
  }

  if (!item.apiBaseUrl) {
    return jsonResponse(500, { code: 'SERVER_ERROR', message: 'Tenant record is missing apiBaseUrl' });
  }

  return jsonResponse(200, {
    tenantCode: item.tenantCode,
    apiBaseUrl: item.apiBaseUrl.replace(/\/+$/, ''),
    cognitoUserPoolId: item.cognitoUserPoolId ?? '',
    cognitoClientId: item.cognitoClientId ?? '',
    cognitoRegion: item.cognitoRegion ?? 'us-east-1',
    ...featureFlags(item),
  });
};
