/** Tenant-level feature flags (server-enforced via discovery + API). */
export interface TenantFeatureFlags {
  /** When false, clients use manual plate entry only; plate API returns 403. */
  analyzePlateEnabled: boolean;
  /** When false, body/scratch AI is skipped; images still upload to S3 with 7-day retention. */
  analyzeBodyEnabled: boolean;
}

export const DEFAULT_TENANT_FEATURE_FLAGS: TenantFeatureFlags = {
  analyzePlateEnabled: false,
  analyzeBodyEnabled: false,
};

export function parseTenantFeatureFlags(raw: {
  analyzePlateEnabled?: unknown;
  analyzeBodyEnabled?: unknown;
}): TenantFeatureFlags {
  return {
    analyzePlateEnabled: raw.analyzePlateEnabled === true,
    analyzeBodyEnabled: raw.analyzeBodyEnabled === true,
  };
}
