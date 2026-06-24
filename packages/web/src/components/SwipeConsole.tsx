import React from 'react';
import { Routes, Route, NavLink, useLocation, useNavigate } from 'react-router-dom';
import { useSwipeable } from 'react-swipeable';
import { EntryForm } from './EntryForm';
import { LiveQueue } from './LiveQueue';
import { AdminDashboard } from './AdminDashboard';
import type { PricingRule } from '@carwash/shared';

const KhalidLogo = '/branding/khalid_logo.svg';
const SnapviewLogo = '/branding/snapview_logo.svg';

type Props = {
  authorizedFetch: (path: string, init?: RequestInit) => Promise<Response>;
  logout: () => void;
  pricing: PricingRule[];
  /** JWT for SSE (same-origin `/api/v1/washes/stream` query param). */
  accessToken: string;
};

const Footer = (props: { onLogout: () => void }) => (
  <footer className="footer-container">
    <span className="footer-text">POWERED BY</span>
    <img src={SnapviewLogo} alt="Snapview" className="builder-logo" />
    <button
      type="button"
      onClick={props.onLogout}
      style={{
        background: 'transparent',
        border: 'none',
        color: 'var(--text-muted)',
        fontSize: '0.65rem',
        textDecoration: 'underline',
        cursor: 'pointer',
        marginLeft: '0.75rem',
        textTransform: 'uppercase',
        letterSpacing: '0.5px',
      }}
    >
      Sign out
    </button>
  </footer>
);

const Header = () => {
  const location = useLocation();
  if (location.pathname !== '/') return null;
  return (
    <div className="header-logo-container">
      <img src={KhalidLogo} alt="Khalid &amp; Co Car Spa" className="header-logo" />
    </div>
  );
};

export function SwipeConsole({ authorizedFetch, logout, pricing, accessToken }: Props) {
  const navigate = useNavigate();
  const location = useLocation();

  const routesOrder = ['/', '/queue', '/admin'];
  const swipeHandlers = useSwipeable({
    onSwipedLeft: () => {
      const idx = routesOrder.indexOf(location.pathname);
      if (idx !== -1 && idx < routesOrder.length - 1) {
        navigate(routesOrder[idx + 1]);
      }
    },
    onSwipedRight: () => {
      const idx = routesOrder.indexOf(location.pathname);
      if (idx > 0) {
        navigate(routesOrder[idx - 1]);
      }
    },
    preventScrollOnSwipe: true,
    trackMouse: false,
  });

  return (
    <div {...swipeHandlers} style={{ minHeight: '100vh', display: 'flex', flexDirection: 'column', paddingTop: '3.5rem' }}>
      <Header />

      <nav className="nav-bar">
        <NavLink to="/" className={({ isActive }: { isActive: boolean }) => (isActive ? 'nav-link active' : 'nav-link')} end>
          New
          <br />
          Entry
        </NavLink>
        <NavLink to="/queue" className={({ isActive }: { isActive: boolean }) => (isActive ? 'nav-link active' : 'nav-link')}>
          Live
          <br />
          Queue
        </NavLink>
        <NavLink to="/admin" className={({ isActive }: { isActive: boolean }) => (isActive ? 'nav-link active' : 'nav-link')}>
          Admin
          <br />
          Dashboard
        </NavLink>
      </nav>

      <main style={{ paddingBottom: '1rem' }}>
        <Routes>
          <Route
            path="/"
            element={
              <EntryForm authorizedFetch={authorizedFetch} pricing={pricing} onCreated={() => navigate('/queue')} />
            }
          />
          <Route path="/queue" element={<LiveQueue authorizedFetch={authorizedFetch} accessToken={accessToken} />} />
          <Route path="/admin" element={<AdminDashboard authorizedFetch={authorizedFetch} />} />
        </Routes>
      </main>

      <Footer onLogout={logout} />
    </div>
  );
}
