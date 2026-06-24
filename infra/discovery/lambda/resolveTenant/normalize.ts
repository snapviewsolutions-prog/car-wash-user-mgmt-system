/** Normalize tenant code: uppercase, trim, allow A-Z 0-9 _ - */
export function normalizeTenantCode(raw: string): string {
  return raw.trim().toUpperCase().replace(/[^A-Z0-9_-]/g, '');
}
