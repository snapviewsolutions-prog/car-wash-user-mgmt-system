import React, { useState } from 'react';
import {
  View,
  Text,
  TextInput,
  TouchableOpacity,
  StyleSheet,
  ActivityIndicator,
  SafeAreaView,
  ScrollView,
  Alert,
} from 'react-native';
import { tokens } from '@carwash/design-tokens';
import { resolveTenantServerless } from '../discovery/discoveryClient';
import {
  configFromServerlessResolve,
  persistInstallationConfig,
  type InstallationConfig,
} from '../config/installationConfig';
import { PLATFORM_DISCOVERY_RESOLVE_URL } from '../discovery/platformDiscovery';
import { INSTALL_KEYS, secureSet } from '../secureStore';

interface Props {
  onComplete: (config: InstallationConfig) => void;
}

/**
 * First-boot setup — tenant code only.
 * Resolves via AWS serverless discovery POST /resolve (no per-tenant build-time secrets).
 */
export function SetupScreen({ onComplete }: Props) {
  const [tenantCode, setTenantCode] = useState('');
  const [loading, setLoading] = useState(false);
  const [devUrl, setDevUrl] = useState('');
  const showDevOverride = typeof __DEV__ !== 'undefined' && __DEV__;

  const submit = async () => {
    const code = tenantCode.trim();
    if (!code) {
      Alert.alert('Setup', 'Enter your tenant code (e.g. KHALID-CO-01).');
      return;
    }

    setLoading(true);
    try {
      if (showDevOverride && devUrl.trim()) {
        await secureSet(INSTALL_KEYS.discoveryResolveUrl, devUrl.trim().replace(/\/+$/, ''));
      }

      const resolved = await resolveTenantServerless(code);
      const config = configFromServerlessResolve(resolved);
      await persistInstallationConfig(config);
      onComplete(config);
    } catch (e: unknown) {
      Alert.alert('Discovery', e instanceof Error ? e.message : String(e));
    } finally {
      setLoading(false);
    }
  };

  return (
    <SafeAreaView style={styles.root}>
      <ScrollView contentContainerStyle={styles.scroll}>
        <View style={styles.card}>
          <Text style={styles.heading}>DEVICE SETUP</Text>
          <Text style={styles.sub}>
            Enter your outlet tenant code. Configuration is fetched securely from the platform
            discovery service — nothing is embedded in this app build.
          </Text>

          <Text style={styles.label}>Tenant code</Text>
          <TextInput
            style={styles.input}
            value={tenantCode}
            onChangeText={setTenantCode}
            placeholder="KHALID-CO-01"
            placeholderTextColor={tokens.color.textMuted}
            autoCapitalize="characters"
            autoCorrect={false}
          />

          <Text style={[styles.label, { marginTop: 12 }]}>Tenant policy (from server)</Text>
          <Text style={styles.hint}>
            After lookup, plate/body analysis flags are enforced by the API. Defaults are off (manual plate,
            reference photos only).
          </Text>

          <TouchableOpacity style={styles.cta} onPress={() => void submit()} disabled={loading}>
            {loading ? (
              <ActivityIndicator color={tokens.color.onPrimary} />
            ) : (
              <Text style={styles.ctaText}>LOOKUP TENANT</Text>
            )}
          </TouchableOpacity>

          {showDevOverride ? (
            <>
              <Text style={[styles.label, { marginTop: 20 }]}>Dev: SAM local resolve URL (optional)</Text>
              <TextInput
                style={styles.input}
                value={devUrl}
                onChangeText={setDevUrl}
                placeholder="http://10.0.2.2:3000/resolve"
                placeholderTextColor={tokens.color.textMuted}
                autoCapitalize="none"
              />
              <Text style={styles.hint}>Production uses {PLATFORM_DISCOVERY_RESOLVE_URL}</Text>
            </>
          ) : null}
        </View>

        <Text style={styles.footer}>Powered by Car Wash Platform</Text>
      </ScrollView>
    </SafeAreaView>
  );
}

const styles = StyleSheet.create({
  root: { flex: 1, backgroundColor: tokens.color.background },
  scroll: { flexGrow: 1, justifyContent: 'center', padding: tokens.layout.screenHorizontalGutter },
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
    fontSize: 22,
    letterSpacing: tokens.typography.titleLetterSpacingPx,
    textAlign: 'center',
    marginBottom: 8,
  },
  sub: { color: tokens.color.textMuted, textAlign: 'center', marginBottom: 20, fontSize: 13 },
  label: { color: tokens.color.textMuted, marginBottom: 4, fontSize: 12 },
  hint: { color: tokens.color.textMuted, fontSize: 10, marginTop: 4 },
  input: {
    borderWidth: 1,
    borderColor: tokens.color.borderDefault,
    backgroundColor: tokens.color.surfaceElevated,
    color: tokens.color.textPrimary,
    borderRadius: tokens.radius.input,
    padding: 14,
    marginBottom: 12,
    fontSize: 16,
  },
  cta: {
    backgroundColor: tokens.color.primary,
    borderRadius: tokens.radius.button,
    paddingVertical: 16,
    alignItems: 'center',
    marginTop: 8,
  },
  ctaText: { color: tokens.color.onPrimary, fontWeight: '800', letterSpacing: 1 },
  footer: { color: tokens.color.textMuted, textAlign: 'center', marginTop: 24, fontSize: 12 },
});
