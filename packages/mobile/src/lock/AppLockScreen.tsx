import React, { useCallback, useEffect, useState } from 'react';
import {
  View,
  Text,
  TextInput,
  TouchableOpacity,
  StyleSheet,
  ActivityIndicator,
  SafeAreaView,
  Alert,
} from 'react-native';
import * as LocalAuthentication from 'expo-local-authentication';
import { tokens } from '@carwash/design-tokens';
import {
  isPinVaultConfigured,
  setPinVault,
  verifyPinVault,
} from './pinVault';
import { releaseVaultAfterAuth, type UnlockedVault } from './unlockGate';
import type { ReleasedSession } from './sessionVault';

interface Props {
  onUnlock: (vault: UnlockedVault) => void;
}

function parseJwtExp(token: string | null): number | null {
  if (!token) return null;
  try {
    const [, seg] = token.split('.');
    if (!seg) return null;
    const json = JSON.parse(
      typeof globalThis.atob === 'function'
        ? globalThis.atob(seg.replace(/-/g, '+').replace(/_/g, '/'))
        : '{}',
    );
    return typeof json.exp === 'number' ? json.exp * 1000 : null;
  } catch {
    return null;
  }
}

function sessionStillValid(session: ReleasedSession | null): boolean {
  if (!session?.accessToken) return true;
  const expMs = parseJwtExp(session.accessToken);
  if (expMs != null && expMs <= Date.now()) {
    Alert.alert('Session expired', 'Sign in again after unlock.');
    return false;
  }
  return true;
}

/**
 * Cold-start gate — biometric / device passcode / app PIN before tenant config
 * and session tokens leave hardware-backed SecureStore.
 */
export function AppLockScreen({ onUnlock }: Props) {
  const [pin, setPin] = useState('');
  const [loading, setLoading] = useState(false);
  const [needsSetup, setNeedsSetup] = useState(false);
  const [setupPin, setSetupPin] = useState('');
  const [confirmPin, setConfirmPin] = useState('');
  const [biometricAttempted, setBiometricAttempted] = useState(false);

  useEffect(() => {
    void (async () => {
      const pinOk = await isPinVaultConfigured();
      setNeedsSetup(!pinOk);
    })();
  }, []);

  const finishUnlock = async (vault: UnlockedVault) => {
    if (!vault.config) {
      Alert.alert('Unlock', 'Tenant configuration could not be read. Run setup again.');
      return;
    }
    if (!sessionStillValid(vault.session)) {
      onUnlock({ config: vault.config, session: null });
      return;
    }
    onUnlock(vault);
  };

  const tryBiometric = useCallback(async (): Promise<boolean> => {
    const hw = await LocalAuthentication.hasHardwareAsync();
    const enrolled = await LocalAuthentication.isEnrolledAsync();
    if (!hw || !enrolled) return false;

    const result = await LocalAuthentication.authenticateAsync({
      promptMessage: 'Unlock Car Wash App',
      cancelLabel: 'Use PIN',
      disableDeviceFallback: false,
      fallbackLabel: 'Device passcode',
    });

    if (!result.success) {
      return false;
    }

    const vault = await releaseVaultAfterAuth();
    await finishUnlock(vault);
    return true;
  }, []);

  useEffect(() => {
    if (needsSetup) return;
    void (async () => {
      setBiometricAttempted(true);
      await tryBiometric();
    })();
  }, [needsSetup, tryBiometric]);

  const unlockWithPin = async () => {
    setLoading(true);
    try {
      const result = await verifyPinVault(pin);
      if (!result.ok) {
        if ('lockedUntil' in result && result.lockedUntil) {
          const secs = Math.ceil((result.lockedUntil - Date.now()) / 1000);
          Alert.alert('Locked', `Too many attempts. Try again in ${secs}s.`);
        } else {
          Alert.alert('PIN', 'Incorrect PIN.');
        }
        return;
      }

      const vault = await releaseVaultAfterAuth();
      await finishUnlock({ ...vault, session: vault.session ?? result.session });
    } finally {
      setLoading(false);
    }
  };

  const saveInitialPin = async () => {
    if (setupPin.length < 4 || setupPin !== confirmPin) {
      Alert.alert('PIN', 'PINs must match and be at least 4 digits.');
      return;
    }
    setLoading(true);
    try {
      await setPinVault(setupPin);
      setNeedsSetup(false);
      const vault = await releaseVaultAfterAuth();
      await finishUnlock(vault);
    } finally {
      setLoading(false);
    }
  };

  if (needsSetup) {
    return (
      <SafeAreaView style={styles.root}>
        <View style={styles.card}>
          <Text style={styles.heading}>SET APP PIN</Text>
          <Text style={styles.sub}>Required fallback when biometrics fail</Text>
          <TextInput
            style={styles.pinInput}
            value={setupPin}
            onChangeText={setSetupPin}
            keyboardType="number-pad"
            secureTextEntry
            maxLength={8}
            placeholder="••••"
            placeholderTextColor={tokens.color.textMuted}
          />
          <TextInput
            style={styles.pinInput}
            value={confirmPin}
            onChangeText={setConfirmPin}
            keyboardType="number-pad"
            secureTextEntry
            maxLength={8}
            placeholder="Confirm"
            placeholderTextColor={tokens.color.textMuted}
          />
          <TouchableOpacity style={styles.cta} onPress={() => void saveInitialPin()} disabled={loading}>
            {loading ? (
              <ActivityIndicator color={tokens.color.onPrimary} />
            ) : (
              <Text style={styles.ctaText}>SAVE PIN</Text>
            )}
          </TouchableOpacity>
        </View>
      </SafeAreaView>
    );
  }

  return (
    <SafeAreaView style={styles.root}>
      <View style={styles.card}>
        <Text style={styles.heading}>UNLOCK APP</Text>
        <Text style={styles.sub}>
          {biometricAttempted
            ? 'Tenant config and session stay sealed until you authenticate'
            : 'Authenticate to continue'}
        </Text>
        <TextInput
          style={styles.pinInput}
          value={pin}
          onChangeText={setPin}
          keyboardType="number-pad"
          secureTextEntry
          maxLength={8}
          placeholder="••••"
          placeholderTextColor={tokens.color.textMuted}
          textAlign="center"
        />
        <TouchableOpacity style={styles.cta} onPress={() => void unlockWithPin()} disabled={loading}>
          {loading ? (
            <ActivityIndicator color={tokens.color.onPrimary} />
          ) : (
            <Text style={styles.ctaText}>UNLOCK APP</Text>
          )}
        </TouchableOpacity>
        <TouchableOpacity style={styles.link} onPress={() => void tryBiometric()}>
          <Text style={styles.linkText}>Use biometrics / device passcode</Text>
        </TouchableOpacity>
      </View>
      <Text style={styles.footer}>Configuration is not loaded until authentication succeeds</Text>
    </SafeAreaView>
  );
}

const styles = StyleSheet.create({
  root: {
    flex: 1,
    backgroundColor: tokens.color.background,
    justifyContent: 'center',
    padding: tokens.layout.screenHorizontalGutter,
  },
  card: {
    backgroundColor: tokens.color.surfaceCard,
    borderRadius: tokens.radius.card,
    borderWidth: 1,
    borderColor: tokens.color.primary,
    padding: 24,
  },
  heading: {
    color: tokens.color.primary,
    fontWeight: '800',
    fontSize: 28,
    textAlign: 'center',
    letterSpacing: 2,
    marginBottom: 12,
  },
  sub: { color: tokens.color.textMuted, textAlign: 'center', marginBottom: 16, fontSize: 12 },
  pinInput: {
    fontSize: 32,
    letterSpacing: 12,
    color: tokens.color.textPrimary,
    borderBottomWidth: 2,
    borderBottomColor: tokens.color.primary,
    paddingVertical: 12,
    marginBottom: 24,
  },
  cta: {
    backgroundColor: tokens.color.primary,
    borderRadius: tokens.radius.button,
    paddingVertical: 16,
    alignItems: 'center',
  },
  ctaText: { color: tokens.color.onPrimary, fontWeight: '800', letterSpacing: 1 },
  link: { marginTop: 16, alignItems: 'center' },
  linkText: { color: tokens.color.primaryHover },
  footer: { color: tokens.color.textMuted, textAlign: 'center', marginTop: 24, fontSize: 11 },
});
