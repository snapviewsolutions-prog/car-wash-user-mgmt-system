import React from 'react';
import { View, Text, TouchableOpacity, StyleSheet } from 'react-native';
import {
  VEHICLE_SEGMENT_IDS,
  VEHICLE_SEGMENT_LABELS,
  type VehicleSegmentId,
} from '@carwash/shared';
import { tokens } from '@carwash/design-tokens';

interface Props {
  captured: Partial<Record<VehicleSegmentId, boolean>>;
  activeSegment?: VehicleSegmentId;
  onSelect: (id: VehicleSegmentId) => void;
}

/** P9.1 — six gold-outline wedges on black schematic. */
export function GarmentTopView({ captured, activeSegment, onSelect }: Props) {
  return (
    <View style={styles.wrap} accessibilityRole="menu">
      <Text style={styles.title}>VEHICLE SEGMENTS</Text>
      <View style={styles.schematic}>
        {VEHICLE_SEGMENT_IDS.map((id) => {
          const done = captured[id];
          const active = activeSegment === id;
          const pos = WEDGE_POSITION[id];
          return (
            <TouchableOpacity
              key={id}
              style={[styles.wedge, pos, done && styles.wedgeDone, active && styles.wedgeActive]}
              onPress={() => onSelect(id)}
              accessibilityLabel={`${VEHICLE_SEGMENT_LABELS[id]}${done ? ', captured' : ', not captured'}`}
              accessibilityState={{ selected: active }}
            >
              <Text style={styles.wedgeText}>{VEHICLE_SEGMENT_LABELS[id]}</Text>
            </TouchableOpacity>
          );
        })}
      </View>
    </View>
  );
}

const WEDGE_POSITION: Record<VehicleSegmentId, object> = {
  front: { top: 8, left: '32%', width: '36%' },
  rear: { bottom: 8, left: '32%', width: '36%' },
  left_side: { top: 72, left: 4, width: '28%' },
  right_side: { top: 72, right: 4, width: '28%' },
  left_quarter: { top: 40, left: '18%', width: '22%' },
  right_quarter: { top: 40, right: '18%', width: '22%' },
};

const styles = StyleSheet.create({
  wrap: {
    borderWidth: 2,
    borderColor: tokens.color.primary,
    borderRadius: tokens.radius.card,
    padding: 12,
    backgroundColor: tokens.color.background,
    marginVertical: 12,
  },
  title: {
    color: tokens.color.primary,
    fontWeight: '800',
    letterSpacing: 2,
    textAlign: 'center',
    marginBottom: 8,
  },
  schematic: {
    height: 280,
    position: 'relative',
    alignSelf: 'center',
    width: '100%',
    maxWidth: 320,
  },
  wedge: {
    position: 'absolute',
    backgroundColor: tokens.color.surfaceElevated,
    borderWidth: 2,
    borderColor: tokens.color.primary,
    borderRadius: 12,
    padding: 6,
    minWidth: 72,
  },
  wedgeDone: { borderColor: tokens.color.success },
  wedgeActive: { backgroundColor: tokens.color.primaryHover },
  wedgeText: { color: tokens.color.textPrimary, fontSize: 10, fontWeight: '700', textAlign: 'center' },
});
