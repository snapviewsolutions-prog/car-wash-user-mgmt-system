import { StorageProvider } from './StorageProvider';
import { MemoryStorageProvider } from './MemoryStorageProvider';
import { S3StorageProvider } from './S3StorageProvider';
import type { StorageContext } from '../../services/storageContext';

let defaultStorageProvider: StorageProvider | null = null;
const contextCache = new Map<string, StorageProvider>();

function cacheKey(ctx: StorageContext): string {
  return `${ctx.bucket}::${ctx.keyPrefix}`;
}

/**
 * Storage Provider Factory.
 *
 * Tests use in-memory storage. Production resolves per-customer bucket/prefix via {@link StorageContext}.
 */
export function getStorageProvider(context?: StorageContext): StorageProvider {
  if (process.env.NODE_ENV === 'test') {
    if (!defaultStorageProvider) {
      defaultStorageProvider = new MemoryStorageProvider();
    }
    return defaultStorageProvider;
  }

  if (context) {
    const key = cacheKey(context);
    const cached = contextCache.get(key);
    if (cached) return cached;
    const provider = new S3StorageProvider(context);
    contextCache.set(key, provider);
    return provider;
  }

  if (!defaultStorageProvider) {
    defaultStorageProvider = new S3StorageProvider();
  }
  return defaultStorageProvider;
}

/** Test hook — reset singletons between suites. */
export function __resetStorageProvidersForTests(): void {
  defaultStorageProvider = null;
  contextCache.clear();
}
