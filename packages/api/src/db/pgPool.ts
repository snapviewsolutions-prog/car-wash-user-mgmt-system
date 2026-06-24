import { Pool, PoolClient } from 'pg';

let pool: Pool | null = null;

export function isDatabaseEnabled(): boolean {
  const url = process.env.DATABASE_URL?.trim();
  return !!url && process.env.NODE_ENV !== 'test';
}

export function getPgPool(): Pool {
  if (!isDatabaseEnabled()) {
    throw new Error('[pg] DATABASE_URL is not configured.');
  }
  if (!pool) {
    pool = new Pool({ connectionString: process.env.DATABASE_URL });
  }
  return pool;
}

export async function withPgClient<T>(fn: (client: PoolClient) => Promise<T>): Promise<T> {
  const client = await getPgPool().connect();
  try {
    return await fn(client);
  } finally {
    client.release();
  }
}

/** Close pool — tests / graceful shutdown. */
export async function closePgPool(): Promise<void> {
  if (pool) {
    await pool.end();
    pool = null;
  }
}
