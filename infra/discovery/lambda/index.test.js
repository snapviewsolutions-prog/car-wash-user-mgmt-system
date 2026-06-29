const test = require('node:test');
const assert = require('node:assert/strict');
const jwt = require('jsonwebtoken');
const bcrypt = require('bcryptjs');
const {
  activationPayload,
  mapSubscription,
  ensureLicense,
  verifyEnrollmentToken,
  activateFirstTime,
  coded,
} = require('./lib');

test('activationPayload maps tenant fields', () => {
  const payload = activationPayload({
    enterpriseId: 'acme',
    name: 'Acme Wash',
    apiBaseUrl: 'https://api.acme.example.com',
    themePreset: 'golden_premium',
    awsAccountId: '123456789012',
    subscriptionPlan: 'trial',
    subscriptionStatus: 'active',
    subscriptionExpiresAt: '2027-01-01T00:00:00.000Z',
  });

  assert.equal(payload.enterpriseId, 'acme');
  assert.equal(payload.apiBaseUrl, 'https://api.acme.example.com');
  assert.equal(payload.subscription.plan, 'trial');
  assert.equal(payload.subscription.status, 'active');
});

test('mapSubscription warns within renewal window', () => {
  const soon = new Date(Date.now() + 5 * 86400000).toISOString();
  const subscription = mapSubscription({
    subscriptionStatus: 'active',
    subscriptionExpiresAt: soon,
  });
  assert.equal(subscription.showRenewalWarning, true);
});

test('ensureLicense rejects suspended subscription', () => {
  assert.throws(
    () => ensureLicense({ subscriptionStatus: 'suspended' }),
  (error) => error.code === 'LICENSE_SUSPENDED',
  );
});

test('verifyEnrollmentToken accepts HS256 tokens from client API', () => {
  const secret = 'test-jwt-secret';
  const token = jwt.sign(
    {
      type: 'device_enrollment',
      enterpriseId: 'demo-enterprise',
      apiBaseUrl: 'https://api.demo.example.com',
    },
    secret,
    { algorithm: 'HS256', expiresIn: '1h' },
  );

  const payload = verifyEnrollmentToken(token, secret);
  assert.equal(payload.enterpriseId, 'demo-enterprise');
});

test('verifyEnrollmentToken rejects wrong type', () => {
  const secret = 'test-jwt-secret';
  const token = jwt.sign({ type: 'other' }, secret, { algorithm: 'HS256' });
  assert.throws(
    () => verifyEnrollmentToken(token, secret),
    (error) => error.code === 'ENROLLMENT_INVALID',
  );
});

test('activateFirstTime validates install code', async () => {
  const hash = await bcrypt.hash('CLIENT-CODE', 10);
  const row = { installCodeHash: hash };
  const doc = {
    send: async () => ({}),
  };

  const missing = await activateFirstTime(row, '', doc, 'table', 'acme');
  assert.equal(missing.statusCode, 403);
  assert.equal(missing.body.code, 'INSTALL_CODE_REQUIRED');

  const invalid = await activateFirstTime(row, 'wrong', doc, 'table', 'acme');
  assert.equal(invalid.statusCode, 403);
  assert.equal(invalid.body.code, 'INSTALL_CODE_INVALID');

  const ok = await activateFirstTime(row, 'CLIENT-CODE', doc, 'table', 'acme');
  assert.equal(ok, null);
  assert.ok(row.activatedAt);
});

test('coded errors carry status and code', () => {
  const error = coded(402, 'Expired', 'LICENSE_EXPIRED');
  assert.equal(error.statusCode, 402);
  assert.equal(error.code, 'LICENSE_EXPIRED');
});
