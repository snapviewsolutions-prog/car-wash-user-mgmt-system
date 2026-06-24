import React, { useCallback, useEffect, useState } from 'react';
import { BrowserRouter } from 'react-router-dom';
import type { PricingRule } from '@carwash/shared';
import { LoginScreen } from './components/LoginScreen';
import { SwipeConsole } from './components/SwipeConsole';
import { fetchUrl } from './lib/api';

export function App() {
  const [token, setToken] = useState<string | null>(() => sessionStorage.getItem('cw_access'));
  const [refreshTok, setRefreshTok] = useState<string | null>(() => sessionStorage.getItem('cw_refresh'));
  const [pricing, setPricing] = useState<PricingRule[]>([]);

  const authorizedFetch = useCallback(
    async (path: string, init: RequestInit = {}) => {
      const headers = new Headers(init.headers ?? {});
      if (token && !headers.has('Authorization')) {
        headers.set('Authorization', `Bearer ${token}`);
      }
      if (init.body && typeof init.body === 'string' && !headers.has('Content-Type')) {
        headers.set('Content-Type', 'application/json');
      }

      let res = await fetch(fetchUrl(path), { ...init, headers });

      if (res.status === 401 && refreshTok) {
        const r = await fetch(fetchUrl('/api/v1/auth/refresh'), {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ refreshToken: refreshTok }),
        });
        if (r.ok) {
          const j = (await r.json()) as { accessToken: string };
          setToken(j.accessToken);
          sessionStorage.setItem('cw_access', j.accessToken);
          headers.set('Authorization', `Bearer ${j.accessToken}`);
          res = await fetch(fetchUrl(path), { ...init, headers });
        }
      }
      return res;
    },
    [token, refreshTok],
  );

  useEffect(() => {
    if (!token) {
      setPricing([]);
      return;
    }
    let cancelled = false;
    void (async () => {
      const res = await authorizedFetch('/api/v1/pricing/rules');
      if (!res.ok || cancelled) return;
      const j = (await res.json()) as { data?: PricingRule[] };
      setPricing(j.data ?? []);
    })();
    return () => {
      cancelled = true;
    };
  }, [authorizedFetch, token]);

  const onSession = (access: string, refresh: string) => {
    setToken(access);
    setRefreshTok(refresh);
    sessionStorage.setItem('cw_access', access);
    sessionStorage.setItem('cw_refresh', refresh);
  };

  const logout = () => {
    setToken(null);
    setRefreshTok(null);
    sessionStorage.removeItem('cw_access');
    sessionStorage.removeItem('cw_refresh');
  };

  if (!token) {
    return <LoginScreen onSession={onSession} />;
  }

  return (
    <BrowserRouter>
      <SwipeConsole authorizedFetch={authorizedFetch} logout={logout} pricing={pricing} accessToken={token} />
    </BrowserRouter>
  );
}
