import { createRemoteJWKSet, JWTPayload, jwtVerify } from 'jose';

let jwkSetMemo: ReturnType<typeof createRemoteJWKSet> | null = null;
let memoJwksIssuer: string | null = null;

export function jwtHeaderAlg(token: string): string | null {
  const [headerB64] = token.split('.');
  if (!headerB64) return null;
  try {
    const json = Buffer.from(headerB64, 'base64url').toString('utf8');
    const parsed = JSON.parse(json) as { alg?: unknown };
    return typeof parsed.alg === 'string' ? parsed.alg : null;
  } catch {
    return null;
  }
}

export function cognitoIssuerFromEnv(): string | null {
  const poolId = process.env.COGNITO_USER_POOL_ID?.trim();
  const region = process.env.COGNITO_REGION?.trim();
  if (!poolId || !region) return null;
  return `https://cognito-idp.${region}.amazonaws.com/${poolId}`;
}

export function isCognitoAuthConfigured(): boolean {
  return cognitoIssuerFromEnv() !== null;
}

/**
 * Verify an Amazon Cognito **access** or **id** JWT (RS256) using the pool JWKS.
 * When `COGNITO_APP_CLIENT_IDS` is set (comma-separated), `aud` is enforced.
 */
export async function verifyCognitoBearerToken(rawToken: string): Promise<JWTPayload> {
  const issuer = cognitoIssuerFromEnv();
  if (!issuer) {
    throw new Error('Cognito is not configured (missing COGNITO_USER_POOL_ID or COGNITO_REGION).');
  }

  if (jwkSetMemo === null || memoJwksIssuer !== issuer) {
    jwkSetMemo = createRemoteJWKSet(new URL(`${issuer}/.well-known/jwks.json`));
    memoJwksIssuer = issuer;
  }

  const clientIds = process.env.COGNITO_APP_CLIENT_IDS?.split(',')
    .map((s) => s.trim())
    .filter(Boolean);

  const verifyOpts: Parameters<typeof jwtVerify>[2] = { issuer };
  if (clientIds && clientIds.length > 0) {
    verifyOpts.audience = clientIds.length === 1 ? clientIds[0] : clientIds;
  }

  const { payload } = await jwtVerify(rawToken, jwkSetMemo, verifyOpts);

  const use = payload.token_use;
  if (use !== undefined && use !== 'access' && use !== 'id') {
    throw new Error(`Unsupported Cognito token_use: ${String(use)}`);
  }

  return payload;
}

/** Test hook: reset cached JWKS between unit tests. */
export function __resetCognitoJwksCacheForTests(): void {
  jwkSetMemo = null;
  memoJwksIssuer = null;
}
