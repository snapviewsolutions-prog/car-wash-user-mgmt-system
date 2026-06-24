import { jwtHeaderAlg } from '../src/auth/cognitoJwt';

describe('cognitoJwt helpers', () => {
  it('jwtHeaderAlg reads JWT header alg', () => {
    const hdr = Buffer.from(JSON.stringify({ alg: 'RS256', typ: 'JWT' })).toString('base64url');
    expect(jwtHeaderAlg(`${hdr}.e30.sig`)).toBe('RS256');
  });
});
