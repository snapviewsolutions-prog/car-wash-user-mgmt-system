import React, { useEffect, useState, useRef } from 'react';
import { ActivityIndicator, SafeAreaView, View, Platform, AppState, StatusBar } from 'react-native';
import { registerRootComponent } from 'expo';
import { tokens } from '@carwash/design-tokens';
import { SetupScreen } from './installation/SetupScreen';
import { ProfileBootstrapScreen } from './installation/ProfileBootstrapScreen';
import { AppLockScreen } from './lock/AppLockScreen';
import { INSTALL_KEYS, secureGet, secureSet } from './secureStore';
import {
  isSetupComplete,
  releaseInstallationConfig,
  type InstallationConfig,
} from './config/installationConfig';
import { lockSessionCache, type ReleasedSession } from './lock/sessionVault';
import type { UnlockedVault } from './lock/unlockGate';
import { MainApp } from './index';

type Phase = 'loading' | 'setup' | 'bootstrap' | 'lock' | 'main';

async function ensureDeviceFingerprint(): Promise<string> {
  let fp = await secureGet('device.fingerprint');
  if (!fp) {
    fp = `${Platform.OS}-${Math.random().toString(36).slice(2)}-${Date.now()}`;
    await secureSet('device.fingerprint', fp);
  }
  return fp;
}

function AppShell() {
  return (
    <>
      <StatusBar barStyle="light-content" backgroundColor={tokens.color.background} />
      <AppShellInner />
    </>
  );
}

function AppShellInner() {
  const [phase, setPhase] = useState<Phase>('loading');
  const [installConfig, setInstallConfig] = useState<InstallationConfig | null>(null);
  const [deviceFingerprint, setDeviceFingerprint] = useState('');
  const [session, setSession] = useState<ReleasedSession | null>(null);
  const phaseRef = useRef(phase);
  phaseRef.current = phase;

  useEffect(() => {
    void (async () => {
      const fp = await ensureDeviceFingerprint();
      setDeviceFingerprint(fp);

      const setupDone = await isSetupComplete();
      if (!setupDone) {
        setPhase('setup');
        return;
      }

      setPhase('lock');
    })();
  }, []);

  useEffect(() => {
    const sub = AppState.addEventListener('change', (next) => {
      if (next === 'background' || next === 'inactive') {
        lockSessionCache();
        setSession(null);
        setInstallConfig(null);
        if (phaseRef.current === 'main') {
          setPhase('lock');
        }
      }
    });
    return () => sub.remove();
  }, []);

  const enterMain = async (vault: UnlockedVault) => {
    const cfg = vault.config ?? (await releaseInstallationConfig());
    if (!cfg) {
      setPhase('setup');
      return;
    }
    setInstallConfig(cfg);
    setSession(vault.session);

    const enrolled = await secureGet(INSTALL_KEYS.deviceEnrolled);
    if (enrolled !== '1' && cfg.customerId && cfg.tenantId) {
      setPhase('bootstrap');
      return;
    }
    setPhase('main');
  };

  if (phase === 'loading') {
    return (
      <SafeAreaView style={{ flex: 1, backgroundColor: tokens.color.background }}>
        <View style={{ flex: 1, justifyContent: 'center', alignItems: 'center' }}>
          <ActivityIndicator color={tokens.color.primary} size="large" />
        </View>
      </SafeAreaView>
    );
  }

  if (phase === 'setup') {
    return (
      <SetupScreen
        onComplete={() => {
          setPhase('lock');
        }}
      />
    );
  }

  if (phase === 'bootstrap' && installConfig) {
    return (
      <ProfileBootstrapScreen
        config={installConfig}
        deviceFingerprint={deviceFingerprint}
        onComplete={() => setPhase('lock')}
      />
    );
  }

  if (phase === 'lock') {
    return (
      <AppLockScreen
        onUnlock={(vault) => {
          void enterMain(vault);
        }}
      />
    );
  }

  if (!installConfig) {
    return null;
  }

  return (
    <MainApp
      apiBaseUrl={installConfig.apiBaseUrl}
      initialSession={session}
      onSessionChange={setSession}
      installConfig={installConfig}
      onInstallConfigPatch={setInstallConfig}
    />
  );
}

registerRootComponent(AppShell);
export default AppShell;
