import React, { useState } from 'react';
import {
  View,
  Text,
  TextInput,
  TouchableOpacity,
  StyleSheet,
  ActivityIndicator,
  SafeAreaView,
  Alert,
  Platform,
} from 'react-native';
import { tokens } from '@carwash/design-tokens';
import { INSTALL_KEYS, secureSet } from '../secureStore';
import type { InstallationConfig } from '../config/installationConfig';

interface Props {
  config: InstallationConfig;
  deviceFingerprint: string;
  onComplete: () => void;
}

/** P4.3 — bind device after install; emits DEVICE_ENROLLED telemetry via API. */
export function ProfileBootstrapScreen({ config, deviceFingerprint, onComplete }: Props) {
  const [displayName, setDisplayName] = useState('');
  const [biometric, setBiometric] = useState(true);
  const [loading, setLoading] = useState(false);

  const enroll = async () => {
    if (!config.customerId || !config.tenantId) {
      await secureSet(INSTALL_KEYS.deviceEnrolled, '1');
      onComplete();
      return;
    }

    setLoading(true);
    try {
      const headers: Record<string, string> = { 'Content-Type': 'application/json' };
      if (config.onboardingToken) {
        headers['X-Onboarding-Token'] = config.onboardingToken;
      }

      const res = await fetch(`${config.apiBaseUrl}/api/v1/tenancy/enroll-device/public`, {
        method: 'POST',
        headers,
        body: JSON.stringify({
          customerId: config.customerId,
          tenantId: config.tenantId,
          deviceFingerprint,
          biometricEnabled: biometric,
        }),
      });

      if (!res.ok) {
        const j = await res.json().catch(() => ({}));
        throw new Error(typeof j.message === 'string' ? j.message : `Enrollment failed (${res.status})`);
      }

      const body = await res.json();
      console.log('[telemetry]', body.telemetryEvent ?? 'DEVICE_ENROLLED');
      await secureSet(INSTALL_KEYS.deviceEnrolled, '1');
      if (displayName.trim()) {
        await secureSet('install.display_name', displayName.trim());
      }
      onComplete();
    } catch (e: unknown) {
      Alert.alert('Enrollment', e instanceof Error ? e.message : String(e));
    } finally {
      setLoading(false);
    }
  };

  return (
    <SafeAreaView style={styles.root}>
      <View style={styles.card}>
        <Text style={styles.heading}>PROFILE BOOTSTRAP</Text>
        <Text style={styles.sub}>Customer: {config.customerId}</Text>

        <Text style={styles.label}>Display name (optional)</Text>
        <TextInput
          style={styles.input}
          value={displayName}
          onChangeText={setDisplayName}
          placeholder="Supervisor name"
          placeholderTextColor={tokens.color.textMuted}
        />

        <TouchableOpacity
          style={[styles.toggle, biometric && styles.toggleOn]}
          onPress={() => setBiometric((v) => !v)}
        >
          <Text style={styles.toggleText}>
            Biometric unlock {biometric ? 'ON' : 'OFF'} {Platform.OS === 'android' ? '(fingerprint)' : ''}
          </Text>
        </TouchableOpacity>

        <TouchableOpacity style={styles.cta} onPress={enroll} disabled={loading}>
          {loading ? (
            <ActivityIndicator color={tokens.color.onPrimary} />
          ) : (
            <Text style={styles.ctaText}>BIND DEVICE</Text>
          )}
        </TouchableOpacity>
      </View>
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
    borderColor: tokens.color.borderDefault,
    padding: 20,
  },
  heading: {
    color: tokens.color.primary,
    fontWeight: '800',
    fontSize: 20,
    textAlign: 'center',
    marginBottom: 8,
  },
  sub: { color: tokens.color.textMuted, textAlign: 'center', marginBottom: 16 },
  label: { color: tokens.color.textMuted, marginBottom: 4 },
  input: {
    borderWidth: 1,
    borderColor: tokens.color.borderDefault,
    backgroundColor: tokens.color.surfaceElevated,
    color: tokens.color.textPrimary,
    borderRadius: tokens.radius.input,
    padding: 12,
    marginBottom: 12,
  },
  toggle: {
    borderWidth: 1,
    borderColor: tokens.color.borderDefault,
    borderRadius: tokens.radius.button,
    padding: 12,
    marginBottom: 16,
  },
  toggleOn: { borderColor: tokens.color.primary },
  toggleText: { color: tokens.color.textPrimary, textAlign: 'center' },
  cta: {
    backgroundColor: tokens.color.primary,
    borderRadius: tokens.radius.button,
    paddingVertical: 16,
    alignItems: 'center',
  },
  ctaText: { color: tokens.color.onPrimary, fontWeight: '800' },
});
