import { secureDelete, secureGet, secureSet, VAULT_KEYS } from '../secureStore';

const AUTH_PROMPT = 'Authenticate to access your session';

export interface ReleasedSession {
  accessToken: string;
  refreshToken: string;
}

/** In-memory session — cleared on background / failed biometric (not persisted in JS heap across locks). */
let memorySession: ReleasedSession | null = null;

/**
 * Seal tokens in hardware-backed SecureStore. Call after login while user is unlocked.
 */
export async function sealSessionTokens(accessToken: string, refreshToken: string): Promise<void> {
  memorySession = null;
  await secureSet(VAULT_KEYS.accessToken, accessToken, {
    requireAuthentication: true,
    authenticationPrompt: AUTH_PROMPT,
  });
  await secureSet(VAULT_KEYS.refreshToken, refreshToken, {
    requireAuthentication: true,
    authenticationPrompt: AUTH_PROMPT,
  });
}

/**
 * Release session from SecureStore — ONLY after biometric or PIN gate succeeds.
 * Never call on cold start before LocalAuthentication.
 */
export async function releaseSessionTokens(): Promise<ReleasedSession | null> {
  if (memorySession) return memorySession;

  const accessToken = await secureGet(VAULT_KEYS.accessToken, {
    requireAuthentication: true,
    authenticationPrompt: AUTH_PROMPT,
  });
  const refreshToken = await secureGet(VAULT_KEYS.refreshToken, {
    requireAuthentication: true,
    authenticationPrompt: AUTH_PROMPT,
  });

  if (!accessToken || !refreshToken) {
    return null;
  }

  memorySession = { accessToken, refreshToken };
  return memorySession;
}

/** Drop in-memory session without deleting sealed keychain entries. */
export function lockSessionCache(): void {
  memorySession = null;
}

export async function clearSealedSession(): Promise<void> {
  memorySession = null;
  await secureDelete(VAULT_KEYS.accessToken);
  await secureDelete(VAULT_KEYS.refreshToken);
}

export async function hasSealedSession(): Promise<boolean> {
  if (memorySession) return true;
  const peek = await secureGet(VAULT_KEYS.accessToken);
  return !!peek;
}
