import React, { useCallback, useEffect, useState } from 'react';
import { View, Text, TouchableOpacity, StyleSheet, Alert, ActivityIndicator } from 'react-native';
import { VEHICLE_SEGMENT_IDS, type VehicleSegmentId } from '@carwash/shared';
import { tokens } from '@carwash/design-tokens';
import { GarmentTopView } from '../supervisor/GarmentTopView';
import { SegmentCaptureStore } from '../supervisor/SegmentCaptureStore';

const MOCK_SEGMENT_B64 =
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

interface Props {
  washId: string;
  customerId: string;
  authFetch: (path: string, init?: RequestInit) => Promise<Response>;
  isOnline: boolean;
  onDone: () => void;
}

/** Agent entry — six segment reference photos (offline queue supported). */
export function EntrySegmentCapture({ washId, customerId, authFetch, isOnline, onDone }: Props) {
  const [captured, setCaptured] = useState<Partial<Record<VehicleSegmentId, boolean>>>({});
  const [activeSegment, setActiveSegment] = useState<VehicleSegmentId | undefined>();
  const [loading, setLoading] = useState(false);
  const segmentStore = new SegmentCaptureStore(washId);

  const refreshStatus = useCallback(async () => {
    if (!isOnline) {
      const all = await segmentStore.all();
      const local: Partial<Record<VehicleSegmentId, boolean>> = {};
      for (const id of VEHICLE_SEGMENT_IDS) {
        local[id] = all[id] != null;
      }
      setCaptured(local);
      return;
    }
    const res = await authFetch(`/api/v1/segments/${washId}/status`);
    if (res.ok) {
      const j = (await res.json()) as { segments?: Partial<Record<VehicleSegmentId, boolean>> };
      setCaptured(j.segments ?? {});
    }
  }, [authFetch, isOnline, segmentStore, washId]);

  useEffect(() => {
    void refreshStatus();
  }, [refreshStatus]);

  const drainOffline = useCallback(async () => {
    const ops = await segmentStore.drainOffline();
    for (const op of ops) {
      try {
        await authFetch('/api/v1/segments/capture', {
          method: 'POST',
          body: JSON.stringify(op),
        });
      } catch {
        await segmentStore.enqueueOffline(op);
      }
    }
    await refreshStatus();
  }, [authFetch, refreshStatus, segmentStore]);

  useEffect(() => {
    if (isOnline) void drainOffline();
  }, [isOnline, drainOffline]);

  const captureSegment = async (segmentId: VehicleSegmentId) => {
    setLoading(true);
    const checksum = `${segmentId}-${Date.now()}`.padEnd(64, '0').slice(0, 64);
    const body = {
      washId,
      customerId,
      segmentId,
      checksum,
      imageBase64: MOCK_SEGMENT_B64,
      width: 640,
      height: 480,
    };

    try {
      if (!isOnline) {
        await segmentStore.enqueueOffline({ ...body, imageBase64: MOCK_SEGMENT_B64 });
        await segmentStore.set({
          segmentId,
          imageId: `local-${segmentId}`,
          checksum,
          capturedAt: Date.now(),
        });
        setCaptured((prev) => ({ ...prev, [segmentId]: true }));
        setActiveSegment(segmentId);
        return;
      }

      const res = await authFetch('/api/v1/segments/capture', {
        method: 'POST',
        body: JSON.stringify(body),
      });
      if (!res.ok) {
        const t = await res.text();
        Alert.alert('Capture', t || `HTTP ${res.status}`);
        return;
      }
      const j = (await res.json()) as { image?: { imageId?: string } };
      await segmentStore.set({
        segmentId,
        imageId: j.image?.imageId ?? `img-${segmentId}`,
        checksum,
        capturedAt: Date.now(),
      });
      setActiveSegment(segmentId);
      await refreshStatus();
    } catch (e: unknown) {
      Alert.alert('Capture', e instanceof Error ? e.message : String(e));
    } finally {
      setLoading(false);
    }
  };

  const finish = async () => {
    const complete = await segmentStore.isComplete();
    if (!complete) {
      Alert.alert('Segments', 'Capture all six segments (or finish later from queue).');
      return;
    }
    onDone();
  };

  return (
    <View style={styles.wrap}>
      <Text style={styles.heading}>VEHICLE SEGMENTS (reference)</Text>
      <GarmentTopView
        captured={captured}
        activeSegment={activeSegment}
        onSelect={(id) => {
          setActiveSegment(id);
          void captureSegment(id);
        }}
      />
      {loading ? <ActivityIndicator color={tokens.color.primary} /> : null}
      <TouchableOpacity style={styles.cta} onPress={() => void finish()}>
        <Text style={styles.ctaText}>DONE WITH SEGMENTS</Text>
      </TouchableOpacity>
      <TouchableOpacity style={styles.skip} onPress={onDone}>
        <Text style={styles.skipText}>Skip for now</Text>
      </TouchableOpacity>
    </View>
  );
}

const styles = StyleSheet.create({
  wrap: { marginTop: 16 },
  heading: {
    color: tokens.color.primary,
    fontWeight: '800',
    letterSpacing: 1,
    marginBottom: 8,
    textAlign: 'center',
  },
  cta: {
    backgroundColor: tokens.color.primary,
    borderRadius: tokens.radius.button,
    paddingVertical: 14,
    alignItems: 'center',
    marginTop: 12,
  },
  ctaText: { color: tokens.color.onPrimary, fontWeight: '800' },
  skip: { paddingVertical: 12, alignItems: 'center' },
  skipText: { color: tokens.color.textMuted, fontSize: 13 },
});
