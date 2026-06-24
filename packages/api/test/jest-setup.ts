/**
 * `getStorageProvider()` uses in-memory storage when `NODE_ENV=test` (set by Jest).
 * AWS env vars are not required for automated tests unless a suite overrides NODE_ENV.
 */
