import {
  DEFAULT_TENANT_FEATURE_FLAGS,
  parseTenantFeatureFlags,
  type DiscoveryTenantProfile,
  type TenantFeatureFlags,
} from '@carwash/shared';

export interface DiscoveryRegistryEntry extends DiscoveryTenantProfile {
  organizationId: string;
  outletId: string;
  isActive: boolean;
  updatedAt: string;
}

function normalizeTenantCode(code: string): string {
  return code.trim().toUpperCase().replace(/[^A-Z0-9_-]/g, '');
}

/**
 * In-memory Global Discovery registry (P0 — swap for RDS table in production).
 * Seed via DISCOVERY_TENANTS_JSON env or bootstrap API.
 */
export class DiscoveryRegistry {
  private entries = new Map<string, DiscoveryRegistryEntry>();

  upsert(
    entry: Omit<DiscoveryRegistryEntry, 'updatedAt' | keyof TenantFeatureFlags> &
      Partial<TenantFeatureFlags>,
  ): DiscoveryRegistryEntry {
    const tenantCode = normalizeTenantCode(entry.tenantCode);
    const flags = parseTenantFeatureFlags(entry);
    const record: DiscoveryRegistryEntry = {
      ...DEFAULT_TENANT_FEATURE_FLAGS,
      ...entry,
      ...flags,
      tenantCode,
      updatedAt: new Date().toISOString(),
    };
    this.entries.set(tenantCode, record);
    return record;
  }

  resolve(tenantCode: string): DiscoveryTenantProfile | null {
    const key = normalizeTenantCode(tenantCode);
    const row = this.entries.get(key);
    if (!row || !row.isActive) return null;
    return {
      tenantCode: row.tenantCode,
      displayName: row.displayName,
      apiBaseUrl: row.apiBaseUrl,
      tenantId: row.tenantId,
      customerId: row.customerId,
      organizationId: row.organizationId,
      outletId: row.outletId,
      cognitoRegion: row.cognitoRegion,
      cognitoUserPoolId: row.cognitoUserPoolId,
      cognitoAppClientId: row.cognitoAppClientId,
      ...parseTenantFeatureFlags(row),
    };
  }

  list(): DiscoveryTenantProfile[] {
    return [...this.entries.values()]
      .filter((e) => e.isActive)
      .map((row) => ({
        tenantCode: row.tenantCode,
        displayName: row.displayName,
        apiBaseUrl: row.apiBaseUrl,
        tenantId: row.tenantId,
        customerId: row.customerId,
        organizationId: row.organizationId,
        outletId: row.outletId,
        cognitoRegion: row.cognitoRegion,
        cognitoUserPoolId: row.cognitoUserPoolId,
        cognitoAppClientId: row.cognitoAppClientId,
        ...parseTenantFeatureFlags(row),
      }));
  }
}

export const discoveryRegistry = new DiscoveryRegistry();

export function loadDiscoveryFromEnv(): void {
  const raw = process.env.DISCOVERY_TENANTS_JSON?.trim();
  if (!raw) return;
  try {
    const parsed = JSON.parse(raw) as DiscoveryRegistryEntry[];
    if (!Array.isArray(parsed)) return;
    for (const row of parsed) {
      discoveryRegistry.upsert(row);
    }
    console.log(`[discovery] Loaded ${parsed.length} tenant(s) from DISCOVERY_TENANTS_JSON`);
  } catch (err: unknown) {
    const msg = err instanceof Error ? err.message : String(err);
    console.warn(`[discovery] Failed to parse DISCOVERY_TENANTS_JSON: ${msg}`);
  }
}
