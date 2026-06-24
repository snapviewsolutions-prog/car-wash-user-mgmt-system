import { createApp } from '../src/app';
import { InMemoryDb } from '../src/repositories/InMemoryDb';

function makeRequest(
  app: ReturnType<typeof createApp>,
  method: string,
  path: string,
  options: { body?: unknown; headers?: Record<string, string> } = {},
): Promise<{ status: number; body: Record<string, unknown> }> {
  return new Promise((resolve) => {
    let statusCode = 200;
    let responseBody: Record<string, unknown> = {};

    const rawHeaders = options.headers || {};
    const normalizedHeaders: Record<string, string> = { 'content-type': 'application/json' };
    for (const [key, value] of Object.entries(rawHeaders)) {
      normalizedHeaders[key.toLowerCase()] = value;
    }

    const req: Record<string, unknown> = {
      method,
      url: path,
      body: options.body || {},
      headers: normalizedHeaders,
      params: {},
      query: {},
      ip: '127.0.0.1',
      socket: {},
      on: () => {},
      get: (name: string) => normalizedHeaders[name.toLowerCase()],
    };

    const res = {
      setHeader() {
        return this;
      },
      status(code: number) {
        statusCode = code;
        return this;
      },
      json(body: Record<string, unknown>) {
        responseBody = body;
        resolve({ status: statusCode, body: responseBody });
      },
      end() {
        resolve({ status: statusCode, body: responseBody });
      },
    };

    // eslint-disable-next-line @typescript-eslint/no-explicit-any
    app(req as any, res as any, (err?: any) => {
      if (err) {
        resolve({ status: err.statusCode || 500, body: responseBody });
      }
    });
  });
}

describe('Tenancy bootstrap (P4.2)', () => {
  const app = createApp();

  beforeEach(() => {
    InMemoryDb.clearAll();
    process.env.TENANCY_ONBOARDING_TOKEN = 'test-onboard-token';
  });

  it('creates customer via bootstrap endpoint', async () => {
    const res = await makeRequest(app, 'POST', '/api/v1/tenancy/bootstrap', {
      headers: { 'X-Onboarding-Token': 'test-onboard-token' },
      body: {
        customerId: 'cust-99',
        tenantId: 'tenant-99',
        organizationId: 'org-99',
        outletId: 'outlet-99',
        displayName: 'Acme Wash',
        contactPhone: '9876543210',
      },
    });

    expect(res.status).toBe(201);
    expect(res.body.customerId).toBe('cust-99');
  });

  it('rejects invalid onboarding token', async () => {
    const res = await makeRequest(app, 'POST', '/api/v1/tenancy/bootstrap', {
      headers: { 'X-Onboarding-Token': 'wrong' },
      body: {
        customerId: 'cust-1',
        tenantId: 'tenant-1',
        organizationId: 'org-1',
        outletId: 'outlet-1',
        displayName: 'X',
        contactPhone: '9876543210',
      },
    });
    expect(res.status).toBe(401);
  });
});
