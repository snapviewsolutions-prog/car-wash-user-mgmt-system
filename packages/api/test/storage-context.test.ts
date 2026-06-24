import { AuthContext } from '../src/middleware/authGuard';
import { resolveStorageContext } from '../src/services/storageContext';

describe('resolveStorageContext (P2.2)', () => {
  const baseAuth: AuthContext = {
    userId: 'u1',
    tenantId: 'tenant-1',
    organizationId: 'org-1',
    outletId: 'outlet-1',
    role: 'SUPERVISOR',
    customerId: 'customer-a',
  };

  beforeAll(() => {
    process.env.AWS_S3_BUCKET = 'test-bucket';
    process.env.AWS_REGION = 'us-east-1';
  });

  it('builds customer-scoped prefix from auth', () => {
    const ctx = resolveStorageContext(baseAuth);
    expect(ctx.bucket).toBe('test-bucket');
    expect(ctx.keyPrefix).toContain('customer_id=customer-a');
    expect(ctx.customerId).toBe('customer-a');
  });

  it('rejects cross-customer access', () => {
    expect(() => resolveStorageContext(baseAuth, 'customer-b')).toThrow(/Cross-customer/);
  });

  it('rejects missing customer_id', () => {
    const noCustomer = { ...baseAuth, customerId: undefined };
    expect(() => resolveStorageContext(noCustomer)).toThrow(/customer_id/);
  });
});
