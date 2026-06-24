import { createApp } from '../src/app';
import { discoveryRegistry } from '../src/modules/discovery/DiscoveryRegistry';

function getRequest(
  app: ReturnType<typeof createApp>,
  path: string,
): Promise<{ status: number; body: Record<string, unknown> }> {
  return new Promise((resolve) => {
    let statusCode = 200;
    let responseBody: Record<string, unknown> = {};
    const req: Record<string, unknown> = {
      method: 'GET',
      url: path,
      body: {},
      headers: {},
      params: path.includes('/tenants/') ? { tenantCode: path.split('/').pop() } : {},
      query: {},
      ip: '127.0.0.1',
      socket: {},
      on: () => {},
      get: () => undefined,
      protocol: 'http',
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
    };
    app(req as never, res as never);
  });
}

describe('Discovery API', () => {
  const app = createApp();

  beforeAll(() => {
    discoveryRegistry.upsert({
      tenantCode: 'TESTCO',
      displayName: 'Test Co',
      apiBaseUrl: 'https://api.testco.example.com',
      tenantId: 'tenant-test',
      customerId: 'cust-test',
      organizationId: 'org-test',
      outletId: 'outlet-test',
      isActive: true,
    });
  });

  it('GET /discovery/health returns ok', async () => {
    const res = await getRequest(app, '/api/v1/discovery/health');
    expect(res.status).toBe(200);
    expect(res.body.service).toBe('carwash-discovery');
  });

  it('GET /discovery/tenants/:code resolves profile', async () => {
    const res = await getRequest(app, '/api/v1/discovery/tenants/TESTCO');
    expect(res.status).toBe(200);
    expect(res.body.apiBaseUrl).toBe('https://api.testco.example.com');
  });
});
