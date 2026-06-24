import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { normalizeTenantCode } from './normalize.ts';

describe('normalizeTenantCode', () => {
  it('uppercases and trims', () => {
    assert.equal(normalizeTenantCode('  khalid-co-01  '), 'KHALID-CO-01');
  });

  it('strips invalid characters', () => {
    assert.equal(normalizeTenantCode('ab@#cd'), 'ABCD');
  });
});
