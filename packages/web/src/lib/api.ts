/** Base URL for JSON/fetch calls (empty → same-origin, use Vite proxy in dev/preview). */
export function fetchApiRoot(): string {
  const raw = typeof import.meta !== 'undefined' && import.meta.env?.VITE_API_BASE ? import.meta.env.VITE_API_BASE : '';
  return raw.replace(/\/$/, '');
}

export function fetchUrl(path: string): string {
  const root = fetchApiRoot();
  const p = path.startsWith('/') ? path : `/${path}`;
  return root ? `${root}${p}` : p;
}

/**
 * SSE must stay same-origin as the SPA so `/api` is proxied in dev (`vite`)
 * and `vite preview` without CORS breakage.
 */
export function sseRelativePath(pathAndQuery: string): string {
  return pathAndQuery.startsWith('/') ? pathAndQuery : `/${pathAndQuery}`;
}

export function deadlineMillis(d: unknown): number {
  if (d == null) return 0;
  const o = d as Record<string, unknown>;
  if (typeof o.toMillis === 'function') {
    try {
      return (o.toMillis as () => number)();
    } catch {
      /* fall through */
    }
  }
  const s = typeof o.seconds === 'number' ? o.seconds : undefined;
  const ns = typeof o.nanoseconds === 'number' ? o.nanoseconds : 0;
  if (s !== undefined) return s * 1000 + ns / 1e6;
  if (typeof d === 'string') {
    const t = Date.parse(d);
    return Number.isFinite(t) ? t : 0;
  }
  return 0;
}

export function formatDeadlineTime(d: unknown): string {
  const ms = deadlineMillis(d);
  if (!ms) return '';
  return new Date(ms).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
}
