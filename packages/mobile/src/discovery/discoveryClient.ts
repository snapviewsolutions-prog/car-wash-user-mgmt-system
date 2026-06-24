import type { DiscoveryErrorResponse, ServerlessTenantResolveResponse } from '@carwash/shared';
import { getDiscoveryResolveUrl } from './platformDiscovery';
import { INSTALL_KEYS, secureGet } from '../secureStore';

async function readResolveUrlOverride(): Promise<string | null> {
  return secureGet(INSTALL_KEYS.discoveryResolveUrl);
}

/**
 * POST serverless discovery — Option 2 AWS Lambda + API Gateway.
 */
export async function resolveTenantServerless(
  tenantCode: string,
): Promise<ServerlessTenantResolveResponse> {
  const url = await getDiscoveryResolveUrl(readResolveUrlOverride);
  const res = await fetch(url, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ tenantCode: tenantCode.trim() }),
  });

  const body = (await res.json().catch(() => ({}))) as
    | ServerlessTenantResolveResponse
    | DiscoveryErrorResponse;

  if (!res.ok) {
    const err = body as DiscoveryErrorResponse;
    const msg = err.message ?? `Discovery failed (${res.status})`;
    throw new Error(msg);
  }

  return body as ServerlessTenantResolveResponse;
}
