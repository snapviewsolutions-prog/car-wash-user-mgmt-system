import { generateKeyPair, SignJWT } from 'jose';
import { authGuard, setRevocationChecker } from '../src/middleware/authGuard';
import { UserRepository } from '../src/modules/user/UserRepository';
import { InMemoryDb, createTimestamp } from '../src/repositories/InMemoryDb';
import { __resetCognitoJwksCacheForTests } from '../src/auth/cognitoJwt';
import * as cognitoJwt from '../src/auth/cognitoJwt';

describe('authGuard Cognito path (P1.3)', () => {
  let privateKey: Awaited<ReturnType<typeof generateKeyPair>>['privateKey'];

  beforeAll(async () => {
    process.env.COGNITO_USER_POOL_ID = 'us-east-1_TestPool';
    process.env.COGNITO_REGION = 'us-east-1';
    const pair = await generateKeyPair('RS256');
    privateKey = pair.privateKey;
  });

  beforeEach(() => {
    InMemoryDb.clearAll();
    __resetCognitoJwksCacheForTests();
    setRevocationChecker(async () => false);

    jest.spyOn(cognitoJwt, 'verifyCognitoBearerToken').mockImplementation(async () => ({
      sub: 'cognito-sub-test',
      'custom:tenant_id': 'tenant-demo',
      'custom:organization_id': 'org-demo',
      'custom:outlet_id': 'outlet-demo',
      'custom:customer_id': 'customer-demo',
      'cognito:groups': ['SUPERVISOR'],
    }));
  });

  afterEach(() => {
    jest.restoreAllMocks();
  });

  it('loads provisioned user and applies Cognito group role', async () => {
    const repo = new UserRepository();
    await repo.create({
      userId: 'user-cog',
      cognitoSub: 'cognito-sub-test',
      tenantId: 'tenant-demo',
      organizationId: 'org-demo',
      outletId: 'outlet-demo',
      customerId: 'customer-demo',
      email: 'cog@test.local',
      displayName: 'Cog User',
      role: 'SERVICE_AGENT',
      isActive: true,
      createdBy: 'TEST',
      createdAt: createTimestamp(),
      updatedAt: createTimestamp(),
    });

    const token = await new SignJWT({ sub: 'cognito-sub-test' })
      .setProtectedHeader({ alg: 'RS256', kid: 'test-kid' })
      .setIssuer(`https://cognito-idp.us-east-1.amazonaws.com/us-east-1_TestPool`)
      .setExpirationTime('2h')
      .sign(privateKey);

    const req = {
      headers: { authorization: `Bearer ${token}` },
    } as any;
    const res = {} as any;
    let nextErr: unknown;
    const next = (err?: unknown) => {
      nextErr = err;
    };

    await authGuard(req, res, next);
    expect(nextErr).toBeUndefined();
    expect(req.user?.role).toBe('SUPERVISOR');
    expect(req.user?.customerId).toBe('customer-demo');
  });
});
