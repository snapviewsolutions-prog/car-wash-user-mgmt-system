import fs from 'fs';
import path from 'path';
import { getPgPool, isDatabaseEnabled } from './pgPool';

/**
 * Applies SQL files in `packages/api/migrations/` in lexical order.
 * Idempotent DDL uses IF NOT EXISTS where possible.
 */
export async function runMigrations(): Promise<void> {
  if (!isDatabaseEnabled()) return;

  const migrationsDir = path.resolve(__dirname, '../../migrations');
  if (!fs.existsSync(migrationsDir)) return;

  const files = fs
    .readdirSync(migrationsDir)
    .filter((f) => f.endsWith('.sql'))
    .sort();

  const pool = getPgPool();
  for (const file of files) {
    const sql = fs.readFileSync(path.join(migrationsDir, file), 'utf8');
    await pool.query(sql);
    console.log(`[migrate] applied ${file}`);
  }
}
