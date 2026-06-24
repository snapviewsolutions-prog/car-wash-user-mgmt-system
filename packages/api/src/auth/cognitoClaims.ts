import { JWTPayload } from 'jose';
import { ROLE_HIERARCHY, Role } from '@carwash/shared';

/** Pick the highest-privilege Role present in Cognito `cognito:groups` claims. */
export function highestRoleFromCognitoGroups(groups: unknown): Role | undefined {
  if (!Array.isArray(groups)) return undefined;
  const set = new Set(groups.filter((g): g is string => typeof g === 'string'));
  for (let i = ROLE_HIERARCHY.length - 1; i >= 0; i--) {
    const role = ROLE_HIERARCHY[i];
    if (set.has(role)) return role;
  }
  return undefined;
}

export interface CognitoAuthClaims {
  tenantId?: string;
  organizationId?: string;
  outletId?: string;
  customerId?: string;
  role?: Role;
}

function readCustom(payload: JWTPayload, key: string): string | undefined {
  const v = payload[key];
  return typeof v === 'string' && v.trim() !== '' ? v.trim() : undefined;
}

/** Extract coarse RBAC + tenancy claims from a verified Cognito JWT (P1.2). */
export function extractCognitoAuthClaims(payload: JWTPayload): CognitoAuthClaims {
  const groups = payload['cognito:groups'];
  return {
    tenantId: readCustom(payload, 'custom:tenant_id'),
    organizationId: readCustom(payload, 'custom:organization_id'),
    outletId: readCustom(payload, 'custom:outlet_id'),
    customerId: readCustom(payload, 'custom:customer_id'),
    role: highestRoleFromCognitoGroups(groups),
  };
}

/** Fail-closed when JWT custom attrs disagree with provisioned user row. */
export function assertCognitoClaimsMatchUser(
  claims: CognitoAuthClaims,
  user: { tenantId: string; organizationId: string; outletId: string; customerId?: string; role: Role },
): void {
  const mismatches: string[] = [];
  if (claims.tenantId && claims.tenantId !== user.tenantId) mismatches.push('tenant_id');
  if (claims.organizationId && claims.organizationId !== user.organizationId) mismatches.push('organization_id');
  if (claims.outletId && claims.outletId !== user.outletId) mismatches.push('outlet_id');
  if (claims.customerId && user.customerId && claims.customerId !== user.customerId) {
    mismatches.push('customer_id');
  }
  // Role from `cognito:groups` is authoritative for coarse RBAC (P1.2); DB may lag Lambdas.

  if (mismatches.length > 0) {
    throw new Error(`Cognito claims mismatch: ${mismatches.join(', ')}`);
  }
}
