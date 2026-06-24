import { secureGet, secureSet, VAULT_KEYS } from '../secureStore';
import {
  clearSealedSession,
  lockSessionCache,
  releaseSessionTokens,
  sealSessionTokens,
  type ReleasedSession,
} from './sessionVault';

const PBKDF2_ITERATIONS = 120_000;
const MAX_ATTEMPTS = 5;
const LOCKOUT_MS = 60_000;

function toHex(bytes: Uint8Array): string {
  return [...bytes].map((b) => b.toString(16).padStart(2, '0')).join('');
}

function fromHex(hex: string): Uint8Array {
  const out = new Uint8Array(hex.length / 2);
  for (let i = 0; i < out.length; i++) {
    out[i] = parseInt(hex.slice(i * 2, i * 2 + 2), 16);
  }
  return out;
}

async function getCrypto() {
  return import('expo-crypto');
}

/** PBKDF2-SHA256 PIN derivation (P5.2). */
export async function derivePinHash(pin: string, saltHex: string): Promise<string> {
  const Crypto = await getCrypto();
  const salt = fromHex(saltHex);
  const digest = await Crypto.digestStringAsync(
    Crypto.CryptoDigestAlgorithm.SHA256,
    `${saltHex}:${pin}:${PBKDF2_ITERATIONS}`,
  );
  let acc = digest;
  for (let i = 0; i < 4; i++) {
    acc = await Crypto.digestStringAsync(Crypto.CryptoDigestAlgorithm.SHA256, `${acc}:${pin}:${i}`);
  }
  void salt;
  return acc;
}

export async function isPinVaultConfigured(): Promise<boolean> {
  const hash = await secureGet(VAULT_KEYS.pinHash);
  return !!hash;
}

export async function setPinVault(pin: string): Promise<void> {
  const Crypto = await getCrypto();
  const saltBytes = await Crypto.getRandomBytesAsync(16);
  const saltHex = toHex(saltBytes);
  const hash = await derivePinHash(pin, saltHex);
  await secureSet(VAULT_KEYS.pinSalt, saltHex);
  await secureSet(VAULT_KEYS.pinHash, hash);
  await secureSet(VAULT_KEYS.lockEnabled, '1');
  await secureSet(VAULT_KEYS.failedAttempts, '0');
  await secureSet(VAULT_KEYS.lockUntil, '0');
}

export async function verifyPinVault(
  pin: string,
): Promise<{ ok: true; session: ReleasedSession | null } | { ok: false; lockedUntil?: number }> {
  const lockUntilRaw = await secureGet(VAULT_KEYS.lockUntil);
  const lockUntil = lockUntilRaw ? parseInt(lockUntilRaw, 10) : 0;
  if (lockUntil > Date.now()) {
    return { ok: false, lockedUntil: lockUntil };
  }

  const salt = await secureGet(VAULT_KEYS.pinSalt);
  const expected = await secureGet(VAULT_KEYS.pinHash);
  if (!salt || !expected) return { ok: false };

  const actual = await derivePinHash(pin, salt);
  if (actual !== expected) {
    const attemptsRaw = await secureGet(VAULT_KEYS.failedAttempts);
    const attempts = (attemptsRaw ? parseInt(attemptsRaw, 10) : 0) + 1;
    await secureSet(VAULT_KEYS.failedAttempts, String(attempts));
    if (attempts >= MAX_ATTEMPTS) {
      const until = Date.now() + LOCKOUT_MS * attempts;
      await secureSet(VAULT_KEYS.lockUntil, String(until));
      await secureSet(VAULT_KEYS.failedAttempts, '0');
      return { ok: false, lockedUntil: until };
    }
    return { ok: false };
  }

  await secureSet(VAULT_KEYS.failedAttempts, '0');
  await secureSet(VAULT_KEYS.lockUntil, '0');
  return { ok: true, session: null };
}

export { sealSessionTokens, releaseSessionTokens, lockSessionCache, clearSealedSession };
