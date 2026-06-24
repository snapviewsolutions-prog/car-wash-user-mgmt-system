import React, { useCallback, useEffect, useState } from 'react';
import {
  View,
  Text,
  TouchableOpacity,
  StyleSheet,
  ScrollView,
  ActivityIndicator,
  Alert,
  SafeAreaView,
} from 'react-native';
import { tokens } from '@carwash/design-tokens';
import { normalizePlateKey, type VehicleSegmentId } from '@carwash/shared';
import { GarmentTopView } from './GarmentTopView';
import { SegmentCaptureStore } from './SegmentCaptureStore';
import { nextStep, SUPERVISOR_STEP_LABELS, type SupervisorStep } from './supervisorState';

const MOCK_CAPTURE_B64 =
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M/wHwADBQAJ/l8J8QAAAABJRU5ErkJggg==';

interface Props {
  apiBaseUrl: string;
  authToken: string;
  washId: string;
  customerId: string;
  initialPlate?: string;
  onClose: () => void;
}

export function SupervisorNavigator({
  apiBaseUrl,
  authToken,
  washId,
  customerId,
  initialPlate = '',
  onClose,
}: Props) {
  const [step, setStep] = useState<SupervisorStep>('IDLE');
  const [loading, setLoading] = useState(false);
  const [plateFront, setPlateFront] = useState('');
  const [plateBack, setPlateBack] = useState('');
  const [displayPlate, setDisplayPlate] = useState(initialPlate);
  const [activeSegment, setActiveSegment] = useState<VehicleSegmentId | undefined>();
  const [segmentCaptured, setSegmentCaptured] = useState<Partial<Record<VehicleSegmentId, boolean>>>({});
  const [recommendations, setRecommendations] = useState<{ label: string; priority: string }[]>([]);

  const segmentStore = new SegmentCaptureStore(washId);

  const authFetch = useCallback(
    async (path: string, init: RequestInit = {}) => {
      const headers = new Headers(init.headers ?? {});
      headers.set('Authorization', `Bearer ${authToken}`);
      if (init.body && typeof init.body === 'string' && !headers.has('Content-Type')) {
        headers.set('Content-Type', 'application/json');
      }
      const res = await fetch(`${apiBaseUrl}${path}`, { ...init, headers });
      if (!res.ok) {
        const j = await res.json().catch(() => ({}));
        throw new Error(typeof j.message === 'string' ? j.message : `HTTP ${res.status}`);
      }
      return res;
    },
    [apiBaseUrl, authToken],
  );

  const refreshSegmentStatus = useCallback(async () => {
    const res = await authFetch(`/api/v1/segments/${washId}/status`);
    const j = await res.json();
    setSegmentCaptured(j.segments ?? {});
  }, [authFetch, washId]);

  useEffect(() => {
    if (step === 'SEGMENTS') void refreshSegmentStatus();
  }, [step, refreshSegmentStatus]);

  /** P9.2 — drain offline segment queue when entering capture step. */
  useEffect(() => {
    if (step !== 'SEGMENTS') return;
    void (async () => {
      const ops = await segmentStore.drainOffline();
      for (const op of ops) {
        try {
          await authFetch('/api/v1/segments/capture', {
            method: 'POST',
            body: JSON.stringify(op),
          });
        } catch {
          await segmentStore.enqueueOffline(op);
          break;
        }
      }
      await refreshSegmentStatus();
    })();
  }, [step, authFetch, refreshSegmentStatus, washId]);

  const recognizePlate = async (view: 'front' | 'back') => {
    setLoading(true);
    try {
      const res = await authFetch(`/api/v1/plates/recognize?view=${view}`, {
        method: 'POST',
        body: JSON.stringify({ imageBase64: MOCK_CAPTURE_B64, view }),
      });
      const j = await res.json();
      if (view === 'front') {
        setPlateFront(j.plate);
        setDisplayPlate(j.plate);
      } else {
        setPlateBack(j.plate);
      }
      if (j.manualOverrideRecommended) {
        Alert.alert('Low confidence', 'Verify plate manually before continuing.');
      }
    } catch (e: unknown) {
      Alert.alert('Plate', e instanceof Error ? e.message : String(e));
    } finally {
      setLoading(false);
    }
  };

  const bindVehicle = async () => {
    const plate = displayPlate || plateFront;
    if (!plate) {
      Alert.alert('Plate required');
      return;
    }
    setLoading(true);
    try {
      await authFetch('/api/v1/wash-sessions/bind-vehicle', {
        method: 'POST',
        body: JSON.stringify({ washId, plateNumber: plate }),
      });
      const norm = normalizePlateKey(plate);
      const lookup = await authFetch(
        `/api/v1/customers/vehicles/by-plate?plateNumber=${encodeURIComponent(plate)}`,
      );
      const hit = await lookup.json();
      if (!hit.profile) {
        await authFetch('/api/v1/customers/vehicle-profiles', {
          method: 'POST',
          body: JSON.stringify({ plateNumber: plate }),
        });
      }
      void norm;
      setStep(nextStep('BIND_VEHICLE'));
    } catch (e: unknown) {
      Alert.alert('Bind', e instanceof Error ? e.message : String(e));
    } finally {
      setLoading(false);
    }
  };

  const captureSegment = async (segmentId: VehicleSegmentId) => {
    setLoading(true);
    try {
      const checksum = MOCK_CAPTURE_B64.slice(0, 64).padEnd(64, '0');
      const res = await authFetch('/api/v1/segments/capture', {
        method: 'POST',
        body: JSON.stringify({
          washId,
          customerId,
          segmentId,
          checksum,
          imageBase64: MOCK_CAPTURE_B64,
          width: 1280,
          height: 720,
        }),
      });
      const j = await res.json();
      await segmentStore.set({
        segmentId,
        imageId: j.image.imageId,
        checksum,
        capturedAt: Date.now(),
      });
      await refreshSegmentStatus();
      setActiveSegment(segmentId);
    } catch (e: unknown) {
      await segmentStore.enqueueOffline({
        washId,
        customerId,
        segmentId,
        checksum,
        imageBase64: MOCK_CAPTURE_B64,
      });
      Alert.alert(
        'Segment',
        `${e instanceof Error ? e.message : String(e)}\nQueued for sync when online.`,
      );
    } finally {
      setLoading(false);
    }
  };

  const runScratch = async () => {
    setLoading(true);
    try {
      const res = await authFetch(`/api/v1/wash-sessions/${washId}/scratch-assessment`, {
        method: 'POST',
        body: JSON.stringify({ imageBase64: MOCK_CAPTURE_B64 }),
      });
      const session = await res.json();
      setRecommendations(session.recommendations ?? []);
      setStep('TREATMENT');
    } catch (e: unknown) {
      Alert.alert('Scratch', e instanceof Error ? e.message : String(e));
    } finally {
      setLoading(false);
    }
  };

  const signOff = async () => {
    setLoading(true);
    try {
      await authFetch(`/api/v1/wash-sessions/${washId}/customer-sign-off`, {
        method: 'POST',
        body: JSON.stringify({ signaturePngBase64: MOCK_CAPTURE_B64 }),
      });
      setStep('DONE');
      Alert.alert('Done', 'Supervisor pipeline complete.');
      onClose();
    } catch (e: unknown) {
      Alert.alert('Sign-off', e instanceof Error ? e.message : String(e));
    } finally {
      setLoading(false);
    }
  };

  const advance = () => setStep(nextStep(step));

  return (
    <SafeAreaView style={styles.root}>
      <View style={styles.header}>
        <Text style={styles.logo}>SUPERVISOR</Text>
        <TouchableOpacity onPress={onClose}>
          <Text style={styles.link}>Close</Text>
        </TouchableOpacity>
      </View>

      <View style={styles.pillNav}>
        {(['entry', 'queue', 'admin'] as const).map((t) => (
          <View key={t} style={[styles.pill, t === 'entry' && styles.pillOn]}>
            <Text style={[styles.pillText, t === 'entry' && styles.pillTextOn]}>
              {t === 'entry' ? 'Onboarding' : t}
            </Text>
          </View>
        ))}
      </View>

      <ScrollView contentContainerStyle={styles.body}>
        <Text style={styles.stepLabel}>{SUPERVISOR_STEP_LABELS[step]}</Text>

        {step === 'IDLE' && (
          <TouchableOpacity style={styles.cta} onPress={() => setStep('PLATES_FRONT')}>
            <Text style={styles.ctaText}>START ONBOARDING</Text>
          </TouchableOpacity>
        )}

        {step === 'PLATES_FRONT' && (
          <>
            <TouchableOpacity style={styles.cta} onPress={() => void recognizePlate('front')} disabled={loading}>
              <Text style={styles.ctaText}>CAPTURE FRONT PLATE</Text>
            </TouchableOpacity>
            {plateFront ? <Text style={styles.meta}>Front: {plateFront}</Text> : null}
            <TouchableOpacity style={styles.secondary} onPress={() => setStep('PLATES_BACK')}>
              <Text style={styles.secondaryText}>Next: rear plate</Text>
            </TouchableOpacity>
          </>
        )}

        {step === 'PLATES_BACK' && (
          <>
            <TouchableOpacity style={styles.cta} onPress={() => void recognizePlate('back')} disabled={loading}>
              <Text style={styles.ctaText}>CAPTURE REAR PLATE</Text>
            </TouchableOpacity>
            {plateBack ? <Text style={styles.meta}>Rear: {plateBack}</Text> : null}
            <TouchableOpacity style={styles.secondary} onPress={() => setStep('BIND_VEHICLE')}>
              <Text style={styles.secondaryText}>Bind vehicle profile</Text>
            </TouchableOpacity>
          </>
        )}

        {step === 'BIND_VEHICLE' && (
          <TouchableOpacity style={styles.cta} onPress={() => void bindVehicle()} disabled={loading}>
            <Text style={styles.ctaText}>BIND & CONTINUE</Text>
          </TouchableOpacity>
        )}

        {step === 'SEGMENTS' && (
          <>
            <GarmentTopView
              captured={segmentCaptured}
              activeSegment={activeSegment}
              onSelect={(id) => {
                setActiveSegment(id);
                void captureSegment(id);
              }}
            />
            <TouchableOpacity
              style={styles.cta}
              onPress={async () => {
                const complete = await segmentStore.isComplete();
                if (!complete) {
                  Alert.alert('Segments', 'Capture all six segments before continuing.');
                  return;
                }
                setStep('SCRATCH');
              }}
            >
              <Text style={styles.ctaText}>SEGMENTS COMPLETE</Text>
            </TouchableOpacity>
          </>
        )}

        {step === 'SCRATCH' && (
          <TouchableOpacity style={styles.cta} onPress={() => void runScratch()} disabled={loading}>
            <Text style={styles.ctaText}>RUN SCRATCH ASSESSMENT</Text>
          </TouchableOpacity>
        )}

        {step === 'TREATMENT' && (
          <>
            {recommendations.map((r) => (
              <View key={r.label} style={styles.card}>
                <Text style={styles.cardTitle}>{r.label}</Text>
                <Text style={styles.meta}>Priority: {r.priority}</Text>
              </View>
            ))}
            <TouchableOpacity style={styles.cta} onPress={() => setStep('SIGN_OFF')}>
              <Text style={styles.ctaText}>CUSTOMER SIGN-OFF</Text>
            </TouchableOpacity>
          </>
        )}

        {step === 'SIGN_OFF' && (
          <TouchableOpacity style={styles.cta} onPress={() => void signOff()} disabled={loading}>
            <Text style={styles.ctaText}>SAVE SIGNATURE</Text>
          </TouchableOpacity>
        )}

        {loading ? <ActivityIndicator color={tokens.color.primary} style={{ marginTop: 16 }} /> : null}
        {step !== 'DONE' && step !== 'IDLE' ? (
          <TouchableOpacity style={styles.linkBtn} onPress={advance}>
            <Text style={styles.link}>Skip step →</Text>
          </TouchableOpacity>
        ) : null}
      </ScrollView>

      <Text style={styles.footer}>Powered by Car Wash Platform</Text>
    </SafeAreaView>
  );
}

const styles = StyleSheet.create({
  root: { flex: 1, backgroundColor: tokens.color.background },
  header: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    paddingHorizontal: tokens.layout.screenHorizontalGutter,
    paddingVertical: 12,
  },
  logo: { color: tokens.color.primary, fontWeight: '800', letterSpacing: 2 },
  link: { color: tokens.color.primaryHover },
  pillNav: {
    flexDirection: 'row',
    marginHorizontal: 16,
    backgroundColor: tokens.color.surfaceCard,
    borderRadius: 24,
    padding: 4,
    marginBottom: 8,
  },
  pill: { flex: 1, paddingVertical: 8, alignItems: 'center', borderRadius: 20 },
  pillOn: { backgroundColor: tokens.color.primary },
  pillText: { color: tokens.color.textMuted, fontSize: 12, fontWeight: '600' },
  pillTextOn: { color: tokens.color.onPrimary },
  body: { padding: tokens.layout.screenHorizontalGutter, paddingBottom: 48 },
  stepLabel: {
    color: tokens.color.primary,
    fontSize: 22,
    fontWeight: '800',
    letterSpacing: 1,
    marginBottom: 16,
    textTransform: 'uppercase',
  },
  cta: {
    backgroundColor: tokens.color.primary,
    borderRadius: tokens.radius.button,
    paddingVertical: 16,
    alignItems: 'center',
    marginBottom: 12,
  },
  ctaText: { color: tokens.color.onPrimary, fontWeight: '800' },
  secondary: {
    borderWidth: 1,
    borderColor: tokens.color.primary,
    borderRadius: tokens.radius.button,
    padding: 12,
    alignItems: 'center',
  },
  secondaryText: { color: tokens.color.primary },
  meta: { color: tokens.color.textMuted, marginTop: 8 },
  card: {
    backgroundColor: tokens.color.surfaceElevated,
    borderRadius: tokens.radius.card,
    padding: 12,
    marginBottom: 8,
    borderWidth: 1,
    borderColor: tokens.color.borderDefault,
  },
  cardTitle: { color: tokens.color.textPrimary, fontWeight: '700' },
  footer: { color: tokens.color.textMuted, textAlign: 'center', fontSize: 11, padding: 12 },
  linkBtn: { marginTop: 12, alignItems: 'center' },
});
