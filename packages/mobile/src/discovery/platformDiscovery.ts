/**
 * Global platform discovery endpoint (not tenant-specific).
 * Custom domain: discovery.carwashplatform.com → API Gateway HTTP API /resolve.
 *
 * This is the single public resolver URL for all tenants; per-tenant API/Cognito
 * values are returned at runtime and stored in SecureStore — never baked per build.
 */
export const PLATFORM_DISCOVERY_RESOLVE_URL = 'https://discovery.carwashplatform.com/resolve';

/**
 * Dev-only override stored in SecureStore (`install.discovery_resolve_url`) for
 * `sam local start-api` or staging — never set in production EAS profiles.
 */
export async function getDiscoveryResolveUrl(
  readOverride: () => Promise<string | null>,
): Promise<string> {
  const override = await readOverride();
  if (override?.trim()) {
    return override.trim().replace(/\/+$/, '');
  }
  return PLATFORM_DISCOVERY_RESOLVE_URL;
}
