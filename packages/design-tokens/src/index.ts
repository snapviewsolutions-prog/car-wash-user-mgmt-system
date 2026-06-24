/**
 * Canonical palette from `demo_code/car-wash-user-mgmt-system/src/index.css` (Part AX).
 * Web and mobile should import from here — avoid scattering raw hex literals.
 */

export const tokens = {
  color: {
    background: '#000000',
    surfaceCard: '#121212',
    surfaceElevated: '#1E1E1E',
    primary: '#FFD700',
    primaryHover: '#FDB931',
    onPrimary: '#000000',
    textPrimary: '#FFFFFF',
    textMuted: '#9CA3AF',
    borderDefault: '#333333',
    success: '#10b981',
    danger: '#ef4444',
  },
  effect: {
    /** Halo behind shell (demo body radial gradient apex) */
    bodyGradientCss:
      'radial-gradient(circle at 50% 0%, rgba(255, 215, 0, 0.15) 0%, transparent 50%)',
    glassShadow:
      '0 4px 6px -1px rgba(255, 215, 0, 0.1), 0 2px 4px -1px rgba(0, 0, 0, 0.06)',
    cardElevatedShadow: '0 10px 30px -10px rgba(0, 0, 0, 0.5)',
  },
  radius: {
    card: 16,
    button: 12,
    input: 12,
  },
  typography: {
    headingFontFamily: `'Outfit', 'Inter', system-ui, sans-serif`,
    titleLetterSpacingPx: 1,
  },
  layout: {
    webMaxWidthPx: 800,
    screenHorizontalGutter: 16,
  },
  statusBar: {
    /** Matches P11.6 mandate: light icons on dark shell */
    barStyleLight: true as const,
  },
} as const;

export type DesignTokens = typeof tokens;

/** Same keys as `--*` variables in demo `index.css` for Vite/CSS consumers */
const TOKEN_TO_CSS_VAR: Record<string, string> = {
  '--bg-color': tokens.color.background,
  '--card-bg': tokens.color.surfaceCard,
  '--surface-elevated': tokens.color.surfaceElevated,
  '--primary': tokens.color.primary,
  '--primary-hover': tokens.color.primaryHover,
  '--text-on-primary': tokens.color.onPrimary,
  '--success': tokens.color.success,
  '--danger': tokens.color.danger,
  '--text-main': tokens.color.textPrimary,
  '--text-muted': tokens.color.textMuted,
  '--border-color': tokens.color.borderDefault,
  '--glass-shadow': tokens.effect.glassShadow,
};

/** Apply demo CSS variables to `document.documentElement` (browser only). */
export function applyCssVariablesFromTokens(doc: Pick<Document, 'documentElement'> | null): void {
  if (!doc?.documentElement) return;
  const root = doc.documentElement;
  for (const [k, v] of Object.entries(TOKEN_TO_CSS_VAR)) {
    root.style.setProperty(k, v);
  }
}
