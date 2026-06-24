import crypto from 'crypto';

/** Jest-friendly uuid v4 (uuid@14 is ESM-only). */
export function v4(): string {
  return crypto.randomUUID();
}
