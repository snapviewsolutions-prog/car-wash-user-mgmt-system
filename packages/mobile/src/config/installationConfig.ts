import {
  parseTenantFeatureFlags,
  type ServerlessTenantResolveResponse,
  type TenantFeatureFlags,
} from '@carwash/shared';
import { INSTALL_KEYS, secureGet, secureSet, type SecureStoreWriteOptions } from '../secureStore';

/** Hardware-backed encryption for tenant runtime config (read after biometric unlock). */
export const INSTALL_SECURE: SecureStoreWriteOptions = {
  requireAuthentication: true,
  authenticationPrompt: 'Unlock tenant configuration',
};

export interface InstallationConfig extends TenantFeatureFlags {
  tenantCode: string;
  apiBaseUrl: string;
  cognitoPoolId: string;
  cognitoClientId: string;
  cognitoRegion: string;
  /** Optional — filled after login JWT or legacy bootstrap */
  customerId?: string;
  tenantId?: string;
  onboardingToken?: string;
}

export function configFromServerlessResolve(
  resolved: ServerlessTenantResolveResponse,
): InstallationConfig {
  return {
    tenantCode: resolved.tenantCode,
    apiBaseUrl: resolved.apiBaseUrl.replace(/\/+$/, ''),
    cognitoPoolId: resolved.cognitoUserPoolId,
    cognitoClientId: resolved.cognitoClientId,
    cognitoRegion: resolved.cognitoRegion,
    ...parseTenantFeatureFlags(resolved),
  };
}

/** Plain flag — does not require biometric (routing only). */
export async function isSetupComplete(): Promise<boolean> {
  return (await secureGet(INSTALL_KEYS.setupComplete)) === '1';
}

export async function persistInstallationConfig(config: InstallationConfig): Promise<void> {
  await secureSet(INSTALL_KEYS.setupComplete, '1');
  await secureSet(INSTALL_KEYS.tenantCode, config.tenantCode, INSTALL_SECURE);
  await secureSet(INSTALL_KEYS.apiBaseUrl, config.apiBaseUrl, INSTALL_SECURE);
  await secureSet(INSTALL_KEYS.cognitoPoolId, config.cognitoPoolId, INSTALL_SECURE);
  await secureSet(INSTALL_KEYS.cognitoClientId, config.cognitoClientId, INSTALL_SECURE);
  await secureSet(INSTALL_KEYS.cognitoRegion, config.cognitoRegion, INSTALL_SECURE);
  if (config.customerId) {
    await secureSet(INSTALL_KEYS.customerId, config.customerId, INSTALL_SECURE);
  }
  if (config.tenantId) {
    await secureSet(INSTALL_KEYS.tenantId, config.tenantId, INSTALL_SECURE);
  }
  if (config.onboardingToken) {
    await secureSet(INSTALL_KEYS.onboardingToken, config.onboardingToken, INSTALL_SECURE);
  }
  await secureSet(
    INSTALL_KEYS.analyzePlateEnabled,
    config.analyzePlateEnabled ? '1' : '0',
    INSTALL_SECURE,
  );
  await secureSet(
    INSTALL_KEYS.analyzeBodyEnabled,
    config.analyzeBodyEnabled ? '1' : '0',
    INSTALL_SECURE,
  );
}

/**
 * Decrypt tenant config from SecureStore — call only after biometric/PIN unlock.
 */
export async function releaseInstallationConfig(): Promise<InstallationConfig | null> {
  const tenantCode = await secureGet(INSTALL_KEYS.tenantCode, INSTALL_SECURE);
  const apiBaseUrl = await secureGet(INSTALL_KEYS.apiBaseUrl, INSTALL_SECURE);
  const cognitoPoolId = await secureGet(INSTALL_KEYS.cognitoPoolId, INSTALL_SECURE);
  const cognitoClientId = await secureGet(INSTALL_KEYS.cognitoClientId, INSTALL_SECURE);
  const cognitoRegion = await secureGet(INSTALL_KEYS.cognitoRegion, INSTALL_SECURE);

  if (!tenantCode || !apiBaseUrl || !cognitoRegion) {
    return null;
  }

  const plateFlag = await secureGet(INSTALL_KEYS.analyzePlateEnabled, INSTALL_SECURE);
  const bodyFlag = await secureGet(INSTALL_KEYS.analyzeBodyEnabled, INSTALL_SECURE);

  return {
    tenantCode,
    apiBaseUrl,
    cognitoPoolId: cognitoPoolId ?? '',
    cognitoClientId: cognitoClientId ?? '',
    cognitoRegion,
    customerId: (await secureGet(INSTALL_KEYS.customerId, INSTALL_SECURE)) ?? undefined,
    tenantId: (await secureGet(INSTALL_KEYS.tenantId, INSTALL_SECURE)) ?? undefined,
    onboardingToken: (await secureGet(INSTALL_KEYS.onboardingToken, INSTALL_SECURE)) ?? undefined,
    analyzePlateEnabled: plateFlag === '1',
    analyzeBodyEnabled: bodyFlag === '1',
  };
}

/** @deprecated use isSetupComplete — kept for callers migrating */
export async function loadInstallationConfig(): Promise<InstallationConfig | null> {
  if (!(await isSetupComplete())) return null;
  return releaseInstallationConfig();
}
