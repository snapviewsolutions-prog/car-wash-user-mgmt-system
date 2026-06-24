/**
 * Environment variable validation for the Car Wash Management Platform API.
 *
 * Requirement 4.4: If the API starts without a required environment variable,
 * it SHALL terminate with a descriptive error message identifying the missing
 * variable, without logging any partial secret values.
 */

/**
 * Optional messaging (mock when unset):
 *
 * - Omit `MESSAGING_API_KEY` / leave `MESSAGING_PROVIDER=mock` — notifications logged only.
 * - WhatsApp: `MESSAGING_PROVIDER=whatsapp` + `WHATSAPP_ACCESS_TOKEN` (or `MESSAGING_API_KEY`) + `WHATSAPP_PHONE_NUMBER_ID`.
 * - SMS: `MESSAGING_PROVIDER=sms` + Twilio vars.
 *
 * Optional Amazon Cognito (Phase 1):
 *
 * - `COGNITO_USER_POOL_ID` + `COGNITO_REGION` enable RS256 JWT verification (`authGuard` loads users by Cognito `sub`).
 * - `COGNITO_APP_CLIENT_IDS` — comma-separated app client IDs; validates `aud` when set.
 * - `PROVISION_WEBHOOK_SECRET` — callers send `X-Provisioning-Secret` to `POST /api/v1/auth/internal/provision-user`.
 */

/** Baseline env vars required for every API process. */
export const REQUIRED_ENV_VARS = ['JWT_SECRET', 'JWT_REFRESH_SECRET'] as const;

export type RequiredEnvVar = (typeof REQUIRED_ENV_VARS)[number];

function isAwsStorageRequired(): boolean {
  return process.env.NODE_ENV !== 'test';
}

/** Production / dev: S3 bucket + region. Jest sets NODE_ENV=test and uses in-memory storage. */
function collectConditionalMissingEnv(): string[] {
  const missing: string[] = [];
  if (!isAwsStorageRequired()) return missing;

  if (!process.env.AWS_REGION || process.env.AWS_REGION.trim() === '') {
    missing.push('AWS_REGION');
  }
  if (!process.env.AWS_S3_BUCKET || process.env.AWS_S3_BUCKET.trim() === '') {
    missing.push('AWS_S3_BUCKET');
  }
  return missing;
}

/** Validated, typed configuration object populated by validateEnv(). */
export interface AppConfig {
  JWT_SECRET: string;
  JWT_REFRESH_SECRET: string;
  MESSAGING_API_KEY: string;
  AWS_REGION: string;
  AWS_S3_BUCKET: string;
  PORT: number;
  NODE_ENV: string;
}

/**
 * Validates that all required environment variables are present.
 *
 * If any required variable is absent, logs a descriptive error naming each
 * missing variable and calls process.exit(1) — ensuring the process
 * terminates before accepting any connections.
 *
 * Requirement 4.4: No partial secret values are logged; only variable names.
 *
 * @returns The validated AppConfig object.
 */
export function validateEnv(): AppConfig {
  const missingBase: string[] = REQUIRED_ENV_VARS.filter(
    (key) => !process.env[key] || process.env[key]!.trim() === '',
  );
  const missingConditional = collectConditionalMissingEnv();
  const missing = [...missingBase, ...missingConditional];

  if (missing.length > 0) {
    console.error(
      `[startup] Missing required environment variable(s): ${missing.join(', ')}. ` +
        'The API cannot start without these variables. ' +
        'Please set them before starting the server.',
    );
    process.exit(1);
  }

  return {
    JWT_SECRET: process.env.JWT_SECRET!,
    JWT_REFRESH_SECRET: process.env.JWT_REFRESH_SECRET!,
    MESSAGING_API_KEY: process.env.MESSAGING_API_KEY?.trim() ?? '',
    AWS_REGION: process.env.AWS_REGION?.trim() ?? '',
    AWS_S3_BUCKET: process.env.AWS_S3_BUCKET?.trim() ?? '',
    PORT: parseInt(process.env.PORT ?? '3000', 10),
    NODE_ENV: process.env.NODE_ENV ?? 'development',
  };
}
