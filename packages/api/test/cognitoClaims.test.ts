import { highestRoleFromCognitoGroups } from '../src/auth/cognitoClaims';

describe('cognitoClaims — group → Role', () => {
  it('selects highest-privilege Role when multiple Cognito groups are present', () => {
    expect(highestRoleFromCognitoGroups(['SERVICE_AGENT', 'SUPERVISOR'])).toBe('SUPERVISOR');
    expect(highestRoleFromCognitoGroups(['REGIONAL_MANAGER', 'SUPERVISOR'])).toBe('REGIONAL_MANAGER');
    expect(highestRoleFromCognitoGroups(['SERVICE_AGENT'])).toBe('SERVICE_AGENT');
    expect(highestRoleFromCognitoGroups([])).toBeUndefined();
    expect(highestRoleFromCognitoGroups('bad')).toBeUndefined();
  });
});
