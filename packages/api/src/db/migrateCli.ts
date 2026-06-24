import path from 'path';
import { config as loadEnv } from 'dotenv';

loadEnv({ path: path.resolve(__dirname, '../.env') });

import { runMigrations } from './runMigrations';
import { closePgPool } from './pgPool';

runMigrations()
  .then(() => closePgPool())
  .then(() => {
    console.log('[migrate] done');
    process.exit(0);
  })
  .catch((err) => {
    console.error('[migrate] failed', err);
    process.exit(1);
  });
