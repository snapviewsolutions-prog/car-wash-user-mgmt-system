import { Platform } from 'react-native';

/** Secure persistence — expo-secure-store with hardware-backed options when available. */
let memoryStore: Record<string, string> = {};

export interface SecureStoreWriteOptions {
  /** Require biometric / device passcode to read (Keychain / Keystore). */
  requireAuthentication?: boolean;
  authenticationPrompt?: string;
}

async function getSecureStoreModule() {
  try {
    return await import('expo-secure-store');
  } catch {
    return null;
  }
}

function nativeOptions(opts?: SecureStoreWriteOptions): Record<string, unknown> | undefined {
  if (!opts?.requireAuthentication) return undefined;
  return {
    requireAuthentication: true,
    authenticationPrompt: opts.authenticationPrompt ?? 'Unlock Car Wash App',
    keychainAccessible: 'WhenUnlockedThisDeviceOnly',
  };
}

export async function secureSet(
  key: string,
  value: string,
  opts?: SecureStoreWriteOptions,
): Promise<void> {
  const mod = await getSecureStoreModule();
  if (mod && Platform.OS !== 'web') {
    const options = nativeOptions(opts);
    if (options) {
      await mod.setItemAsync(key, value, options);
    } else {
      await mod.setItemAsync(key, value);
    }
    return;
  }
  memoryStore[key] = value;
}

export async function secureGet(
  key: string,
  opts?: SecureStoreWriteOptions,
): Promise<string | null> {
  const mod = await getSecureStoreModule();
  if (mod && Platform.OS !== 'web') {
    try {
      const options = nativeOptions(opts);
      if (options) {
        return await mod.getItemAsync(key, options);
      }
      return await mod.getItemAsync(key);
    } catch {
      return null;
    }
  }
  return memoryStore[key] ?? null;
}

export async function secureDelete(key: string): Promise<void> {
  const mod = await getSecureStoreModule();
  if (mod && Platform.OS !== 'web') {
    await mod.deleteItemAsync(key);
    return;
  }
  delete memoryStore[key];
}

/** Test-only reset */
export function __resetSecureStoreMemory(): void {
  memoryStore = {};
}

export const INSTALL_KEYS = {
  setupComplete: 'install.setup_complete',
  /** Dev-only override for SAM local / staging resolve URL */
  discoveryResolveUrl: 'install.discovery_resolve_url',
  discoveryHubUrl: 'install.discovery_hub_url',
  customerId: 'install.customer_id',
  apiBaseUrl: 'install.api_base_url',
  tenantId: 'install.tenant_id',
  tenantCode: 'install.tenant_code',
  cognitoPoolId: 'install.cognito_pool_id',
  cognitoClientId: 'install.cognito_client_id',
  cognitoRegion: 'install.cognito_region',
  onboardingToken: 'install.onboarding_token',
  deviceEnrolled: 'install.device_enrolled',
  analyzePlateEnabled: 'install.analyze_plate_enabled',
  analyzeBodyEnabled: 'install.analyze_body_enabled',
} as const;

export const VAULT_KEYS = {
  pinHash: 'vault.pin_hash',
  pinSalt: 'vault.pin_salt',
  refreshToken: 'vault.refresh_token',
  accessToken: 'vault.access_token',
  lockEnabled: 'vault.lock_enabled',
  failedAttempts: 'vault.failed_attempts',
  lockUntil: 'vault.lock_until',
} as const;
