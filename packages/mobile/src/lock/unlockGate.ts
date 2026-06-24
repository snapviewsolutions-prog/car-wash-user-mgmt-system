import { releaseInstallationConfig, type InstallationConfig } from '../config/installationConfig';
import { releaseSessionTokens, type ReleasedSession } from './sessionVault';

export interface UnlockedVault {
  config: InstallationConfig | null;
  session: ReleasedSession | null;
}

/**
 * Release tenant config and session tokens from SecureStore.
 * Call only after expo-local-authentication or PIN verification succeeds.
 */
export async function releaseVaultAfterAuth(): Promise<UnlockedVault> {
  const [config, session] = await Promise.all([
    releaseInstallationConfig(),
    releaseSessionTokens(),
  ]);
  return { config, session };
}
