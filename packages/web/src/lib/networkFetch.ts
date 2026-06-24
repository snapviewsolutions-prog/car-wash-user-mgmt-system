/**
 * Reliable fetch helpers so users see actionable errors instead of silent failures.
 */
import { fetchUrl } from './api';

export async function tryFetch(url: string, init?: RequestInit): Promise<Response> {
  try {
    return await fetch(url, init);
  } catch (e: unknown) {
    if (e instanceof TypeError) {
      throw new Error(
        'Cannot reach the API server. Run the API on port 3000, then open this app via "npm run dev" ' +
          '(or "npm run preview" with proxy) so /api routes are forwarded — not opened as raw static files.',
      );
    }
    throw e;
  }
}

export async function kioskLogin(pin: string): Promise<{
  accessToken: string;
  refreshToken: string;
}> {
  const res = await tryFetch(fetchUrl('/api/v1/auth/kiosk'), {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ accessPin: pin }),
  });
  const j = (await res.json().catch(() => ({}))) as { message?: string; accessToken?: string; refreshToken?: string };
  if (!res.ok) {
    throw new Error(j.message || 'Invalid PIN or server refused login.');
  }
  if (!j.accessToken || !j.refreshToken) {
    throw new Error('Malformed login response from server.');
  }
  return { accessToken: j.accessToken, refreshToken: j.refreshToken };
}

export async function passwordLogin(email: string, password: string): Promise<{
  accessToken: string;
  refreshToken: string;
}> {
  const res = await tryFetch(fetchUrl('/api/v1/auth/login'), {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email, password }),
  });
  const j = (await res.json().catch(() => ({}))) as { message?: string; accessToken?: string; refreshToken?: string };
  if (!res.ok) {
    throw new Error(j.message || 'Login failed.');
  }
  if (!j.accessToken || !j.refreshToken) {
    throw new Error('Malformed login response.');
  }
  return { accessToken: j.accessToken, refreshToken: j.refreshToken };
}
