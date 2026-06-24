import type { TenantFeatureFlags } from './tenantPolicy';

/** Legacy monolith discovery profile (optional fields). */
export interface DiscoveryTenantProfile extends TenantFeatureFlags {
  tenantCode: string;
  displayName: string;
  apiBaseUrl: string;
  tenantId: string;
  customerId: string;
  organizationId?: string;
  outletId?: string;
  cognitoRegion?: string;
  cognitoUserPoolId?: string;
  cognitoAppClientId?: string;
}

/** AWS serverless discovery — POST /resolve response (Option 2). */
export interface ServerlessTenantResolveResponse extends TenantFeatureFlags {
  tenantCode: string;
  apiBaseUrl: string;
  cognitoUserPoolId: string;
  cognitoClientId: string;
  cognitoRegion: string;
}

export interface DiscoveryErrorResponse {
  code: string;
  message: string;
}

/** Onboarding QR payload (v1). */
export interface OnboardingQrPayloadV1 {
  v: 1;
  type: 'carwash-onboarding';
  tenantCode?: string;
  apiBaseUrl?: string;
  tenantId?: string;
  customerId?: string;
  organizationId?: string;
  outletId?: string;
  cognitoRegion?: string;
  cognitoUserPoolId?: string;
  cognitoAppClientId?: string;
  onboardingToken?: string;
}
