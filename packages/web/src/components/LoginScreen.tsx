import React, { useState } from 'react';
import { kioskLogin, passwordLogin } from '../lib/networkFetch';

const KhalidLogo = '/branding/khalid_logo.svg';
const SnapviewLogo = '/branding/snapview_logo.svg';

type Props = {
  onSession: (access: string, refresh: string) => void;
};

export function LoginScreen({ onSession }: Props) {
  const [pin, setPin] = useState('');
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');

  const [staffOpen, setStaffOpen] = useState(false);
  const [email, setEmail] = useState('manager@demo.carwash.local');
  const [password, setPassword] = useState('password123');

  const handleKioskSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    setLoading(true);
    setError('');
    try {
      const s = await kioskLogin(pin);
      onSession(s.accessToken, s.refreshToken);
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : String(err));
    }
    setLoading(false);
  };

  const handleStaffSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    setLoading(true);
    setError('');
    try {
      const s = await passwordLogin(email, password);
      onSession(s.accessToken, s.refreshToken);
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : String(err));
    }
    setLoading(false);
  };

  return (
    <div
      style={{
        display: 'flex',
        flexDirection: 'column',
        justifyContent: 'space-between',
        alignItems: 'center',
        minHeight: '100vh',
        padding: '2rem',
        background: 'var(--bg-color)',
        textAlign: 'center',
        boxSizing: 'border-box',
      }}
    >
      <div style={{ flex: 1 }} />

      <div className="glass-panel" style={{ width: '100%', maxWidth: '350px' }}>
        <img src={KhalidLogo} alt="Khalid &amp; Co" className="header-logo" style={{ maxWidth: '150px', marginBottom: '1rem' }} />

        <h2 style={{ color: 'var(--primary)', marginBottom: '0.5rem', fontSize: '1.2rem' }}>CAR SPA ACCESS</h2>
        <div style={{ color: 'var(--text-muted)', marginBottom: '0.5rem', fontSize: '0.9rem' }}>ENTER LICENSE KEY</div>
        <div style={{ color: 'var(--text-muted)', marginBottom: '2rem', fontSize: '0.75rem' }}>
          Dev default PIN: <code>7864</code> (set <code>KIOSK_ACCESS_PIN</code> in API <code>.env</code>)
        </div>

        <form onSubmit={handleKioskSubmit}>
          <input
            type="password"
            value={pin}
            onChange={(e) => setPin(e.target.value)}
            placeholder="••••"
            aria-label="License key PIN"
            style={{
              textAlign: 'center',
              fontSize: '2rem',
              letterSpacing: '0.8rem',
              marginBottom: '1.5rem',
              background: '#000',
              border: '1px solid var(--border-color)',
              padding: '1.25rem',
            }}
          />

          {error ? (
            <div style={{ color: 'var(--danger)', marginBottom: '1rem', fontWeight: 700 }}>
              {error}
            </div>
          ) : null}

          <button type="submit" className="btn btn-primary" disabled={loading} style={{ opacity: loading ? 0.7 : 1, padding: '1.25rem' }}>
            {loading ? 'VERIFYING...' : 'UNLOCK APP'}
          </button>
        </form>

        <details
          style={{ marginTop: '1.25rem', textAlign: 'left', color: 'var(--text-muted)', fontSize: '0.8rem' }}
          open={staffOpen}
          onToggle={(e) => setStaffOpen((e.target as HTMLDetailsElement).open)}
        >
          <summary style={{ cursor: 'pointer', color: 'var(--primary)', fontWeight: 600 }}>Staff email sign-in</summary>
          <form onSubmit={handleStaffSubmit} style={{ marginTop: '0.75rem', display: 'flex', flexDirection: 'column', gap: '0.5rem' }}>
            <input type="email" value={email} onChange={(e) => setEmail(e.target.value)} placeholder="manager@demo..." />
            <input type="password" value={password} onChange={(e) => setPassword(e.target.value)} placeholder="password" />
            <button type="submit" className="btn btn-primary" disabled={loading} style={{ padding: '0.75rem' }}>
              Sign in as staff
            </button>
            <span style={{ fontSize: '0.7rem', opacity: 0.85 }}>
              Default kiosk PIN signs in as <code>manager@demo.carwash.local</code> (matches Firebase demo Admin access).
            </span>
          </form>
        </details>

        <div style={{ marginTop: '2rem', fontSize: '0.75rem', color: '#444' }}>Secure License Protection</div>
      </div>

      <div style={{ flex: 1, display: 'flex', alignItems: 'flex-end', paddingBottom: '2rem' }}>
        <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: '0.5rem' }}>
          <span style={{ fontSize: '0.65rem', color: '#666', textTransform: 'uppercase', letterSpacing: '1px' }}>Powered by</span>
          <img src={SnapviewLogo} alt="Snapview" style={{ height: '20px', opacity: 0.5 }} />
        </div>
      </div>
    </div>
  );
}
