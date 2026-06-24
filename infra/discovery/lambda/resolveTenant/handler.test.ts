import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import type { APIGatewayProxyEventV2 } from 'aws-lambda';
import { handler } from './index.ts';

function postEvent(body: unknown, method = 'POST'): APIGatewayProxyEventV2 {
  return {
    version: '2.0',
    routeKey: `${method} /resolve`,
    rawPath: '/resolve',
    rawQueryString: '',
    headers: { 'content-type': 'application/json' },
    requestContext: {
      http: { method, path: '/resolve' },
    } as APIGatewayProxyEventV2['requestContext'],
    body: body === undefined ? undefined : JSON.stringify(body),
    isBase64Encoded: false,
  };
}

describe('resolveTenant handler', () => {
  it('OPTIONS returns 204 with CORS', async () => {
    const res = await handler(postEvent(undefined, 'OPTIONS'));
    assert.equal(res.statusCode, 204);
    assert.equal(res.headers?.['Access-Control-Allow-Origin'], '*');
  });

  it('rejects non-POST methods', async () => {
    const res = await handler(postEvent({ tenantCode: 'X' }, 'GET'));
    assert.equal(res.statusCode, 405);
    const body = JSON.parse(res.body ?? '{}');
    assert.equal(body.code, 'METHOD_NOT_ALLOWED');
  });

  it('returns 400 for invalid JSON', async () => {
    const event = postEvent(undefined);
    event.body = '{not-json';
    const res = await handler(event);
    assert.equal(res.statusCode, 400);
    assert.equal(JSON.parse(res.body ?? '{}').code, 'BAD_REQUEST');
  });

  it('returns 400 when tenantCode is missing', async () => {
    const res = await handler(postEvent({}));
    assert.equal(res.statusCode, 400);
    assert.equal(JSON.parse(res.body ?? '{}').code, 'BAD_REQUEST');
  });

  it('returns 400 when tenantCode is empty after trim', async () => {
    const res = await handler(postEvent({ tenantCode: '   ' }));
    assert.equal(res.statusCode, 400);
  });

  it('returns 400 when tenantCode is too short after normalize', async () => {
    const res = await handler(postEvent({ tenantCode: '@' }));
    assert.equal(res.statusCode, 400);
  });

  it('returns 500 when TABLE_NAME is unset', async () => {
    const prev = process.env.TABLE_NAME;
    delete process.env.TABLE_NAME;
    try {
      const res = await handler(postEvent({ tenantCode: 'VALID-CODE' }));
      assert.equal(res.statusCode, 500);
      assert.equal(JSON.parse(res.body ?? '{}').code, 'SERVER_ERROR');
    } finally {
      if (prev !== undefined) process.env.TABLE_NAME = prev;
    }
  });
});
