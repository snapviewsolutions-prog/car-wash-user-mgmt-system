/**
 * AWS Lambda entry — API Gateway HTTP API (serverless-express).
 * Local dev uses `src/server.ts` instead.
 */
import path from 'path';
import { config as loadEnv } from 'dotenv';
import serverless from 'serverless-http';
import type { Handler } from 'aws-lambda';
import { validateEnv } from './config/env';
import { createApp } from './app';
import { runMigrations } from './db/runMigrations';
import { isDatabaseEnabled } from './db/pgPool';
import { seedDiscovery } from './bootstrap/seedDiscovery';

loadEnv({ path: path.resolve(__dirname, '../.env') });

let httpHandler: ReturnType<typeof serverless> | undefined;
let bootPromise: Promise<void> | undefined;

async function bootstrap(): Promise<void> {
  if (!bootPromise) {
    bootPromise = (async () => {
      validateEnv();
      if (isDatabaseEnabled()) {
        await runMigrations();
      }
      seedDiscovery();
    })();
  }
  await bootPromise;
}

export const handler: Handler = async (event, context) => {
  context.callbackWaitsForEmptyEventLoop = false;
  await bootstrap();
  if (!httpHandler) {
    httpHandler = serverless(createApp());
  }
  return httpHandler(event, context);
};
