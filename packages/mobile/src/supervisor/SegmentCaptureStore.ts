import { VEHICLE_SEGMENT_IDS, type VehicleSegmentId } from '@carwash/shared';
import { secureGet, secureSet } from '../secureStore';

const KEY_PREFIX = 'segment.capture.';

export interface SegmentCaptureEntry {
  segmentId: VehicleSegmentId;
  imageId: string;
  checksum: string;
  capturedAt: number;
}

/** P9.2 — maps segment_id → latest capture; persists per wash offline. */
export class SegmentCaptureStore {
  constructor(private washId: string) {}

  private key(segmentId: string) {
    return `${KEY_PREFIX}${this.washId}.${segmentId}`;
  }

  async set(entry: SegmentCaptureEntry): Promise<void> {
    await secureSet(this.key(entry.segmentId), JSON.stringify(entry));
  }

  async get(segmentId: VehicleSegmentId): Promise<SegmentCaptureEntry | null> {
    const raw = await secureGet(this.key(segmentId));
    if (!raw) return null;
    try {
      return JSON.parse(raw) as SegmentCaptureEntry;
    } catch {
      return null;
    }
  }

  async all(): Promise<Record<VehicleSegmentId, SegmentCaptureEntry | null>> {
    const out = {} as Record<VehicleSegmentId, SegmentCaptureEntry | null>;
    for (const id of VEHICLE_SEGMENT_IDS) {
      out[id] = await this.get(id);
    }
    return out;
  }

  async isComplete(): Promise<boolean> {
    const all = await this.all();
    return VEHICLE_SEGMENT_IDS.every((id) => all[id] != null);
  }

  async pendingQueue(): Promise<OfflineSegmentOp[]> {
    const raw = await secureGet(`${KEY_PREFIX}${this.washId}.queue`);
    if (!raw) return [];
    try {
      return JSON.parse(raw) as OfflineSegmentOp[];
    } catch {
      return [];
    }
  }

  async enqueueOffline(op: OfflineSegmentOp): Promise<void> {
    const q = await this.pendingQueue();
    q.push(op);
    await secureSet(`${KEY_PREFIX}${this.washId}.queue`, JSON.stringify(q));
  }

  async drainOffline(): Promise<OfflineSegmentOp[]> {
    const q = await this.pendingQueue();
    await secureSet(`${KEY_PREFIX}${this.washId}.queue`, '[]');
    return q;
  }
}

export interface OfflineSegmentOp {
  washId: string;
  customerId: string;
  segmentId: VehicleSegmentId;
  checksum: string;
  imageBase64: string;
}
