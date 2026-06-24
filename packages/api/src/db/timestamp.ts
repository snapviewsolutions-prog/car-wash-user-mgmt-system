import { Timestamp } from '@carwash/shared';

export function toTimestamp(date: Date = new Date()): Timestamp {
  const ms = date.getTime();
  return {
    seconds: Math.floor(ms / 1000),
    nanoseconds: (ms % 1000) * 1_000_000,
    toDate: () => date,
    toMillis: () => ms,
  };
}

export function timestampFromDb(value: Date | string | null | undefined): Timestamp | undefined {
  if (!value) return undefined;
  const date = value instanceof Date ? value : new Date(value);
  return toTimestamp(date);
}

export function dateFromTimestamp(ts: Timestamp | undefined | null): Date | null {
  if (!ts) return null;
  return ts.toDate();
}
