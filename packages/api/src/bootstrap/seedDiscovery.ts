import { discoveryRegistry, loadDiscoveryFromEnv } from '../modules/discovery/DiscoveryRegistry';
import { DEMO_ORG, DEMO_OUTLET, DEMO_TENANT } from './seedDevData';

/** Seeds default discovery entries for local dev when registry is empty. */
export function seedDiscovery(): void {
  loadDiscoveryFromEnv();

  if (discoveryRegistry.list().length > 0) {
    return;
  }

  const base =
    process.env.DISCOVERY_PUBLIC_BASE_URL?.trim()?.replace(/\/+$/, '') ||
    `http://127.0.0.1:${process.env.PORT ?? '3000'}`;

  discoveryRegistry.upsert({
    tenantCode: 'DEMO',
    displayName: 'Demo Car Wash Outlet',
    apiBaseUrl: base,
    tenantId: DEMO_TENANT,
    customerId: 'customer-demo',
    organizationId: DEMO_ORG,
    outletId: DEMO_OUTLET,
    cognitoRegion: process.env.COGNITO_REGION,
    cognitoUserPoolId: process.env.COGNITO_USER_POOL_ID,
    cognitoAppClientId: process.env.COGNITO_APP_CLIENT_IDS?.split(',')[0]?.trim(),
    isActive: true,
    analyzePlateEnabled: false,
    analyzeBodyEnabled: false,
  });

  console.log(`[discovery] Seeded tenant DEMO → ${base}`);
}
