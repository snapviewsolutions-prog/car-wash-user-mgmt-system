import { AuthService } from '../src/modules/auth/AuthService';
import { InMemoryDb } from '../src/repositories/InMemoryDb';
import { AppError } from '../src/shared/errors';

describe('Cognito user provisioning (P1.4)', () => {
  beforeEach(() => InMemoryDb.clearAll());

  const payload = () => ({
    cognitoSub: 'cognito-sub-abc',
    email: 'person@example.com',
    displayName: 'Person',
    tenantId: 'tenant-1',
    organizationId: 'org-1',
    outletId: 'outlet-1',
    role: 'SUPERVISOR' as const,
  });

  it('creates a user row and returns the same entity on replay (idempotent)', async () => {
    const svc = new AuthService();
    const a = await svc.provisionCognitoUser(payload());
    const b = await svc.provisionCognitoUser({ ...payload(), displayName: 'Other' });

    expect(a.userId).toBe(b.userId);
    expect(b.displayName).toBe('Person');
    expect(a.cognitoSub).toBe('cognito-sub-abc');
    expect(a.email).toBe('person@example.com');
  });

  it('rejects duplicate emails bound to another Cognito sub', async () => {
    const svc = new AuthService();
    await svc.provisionCognitoUser(payload());

    await expect(
      svc.provisionCognitoUser({
        ...payload(),
        cognitoSub: 'different-sub',
      }),
    ).rejects.toBeInstanceOf(AppError);
  });
});
