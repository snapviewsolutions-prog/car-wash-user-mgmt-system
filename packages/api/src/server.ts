/**
 * API server entry point.
 *
 * Validates environment variables first — if any required variable is absent
 * the process exits before a port is bound (Requirement 4.4).
 */

import path from 'path';
import { config as loadEnv } from 'dotenv';

// Load `packages/api/.env` when present (copy from `.env.example` for local dev).
loadEnv({ path: path.resolve(__dirname, '../.env') });

import { validateEnv } from './config/env';
import { createApp } from './app';
import { seedDevData } from './bootstrap/seedDevData';
import { seedDiscovery } from './bootstrap/seedDiscovery';
import { runMigrations } from './db/runMigrations';
import { isDatabaseEnabled } from './db/pgPool';

// Validate environment before doing anything else.
const config = validateEnv();

async function start(): Promise<void> {
  if (isDatabaseEnabled()) {
    await runMigrations();
  } else {
    seedDevData();
  }
  seedDiscovery();

  const app = createApp();
const port = config.PORT;

  app.listen(port, '0.0.0.0', () => {
    console.log(
      `[server] Car Wash API listening on http://0.0.0.0:${port} (${config.NODE_ENV}) — Android emulator: http://10.0.2.2:${port}`,
    );
  });
}

if (!process.env.AWS_LAMBDA_FUNCTION_NAME) {
  start().catch((err) => {
    console.error('[server] Failed to start:', err);
    process.exit(1);
  });
}
