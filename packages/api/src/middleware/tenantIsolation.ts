import { Request, Response, NextFunction } from 'express';
import { AppError } from '../shared/errors';

/**
 * Tenant and Outlet Isolation Middleware.
 *
 * Requirement 1.2: Verify authenticated User's tenantId and outletId match the resource's tenantId and outletId.
 * Requirement 1.3: Returns HTTP 403 on mismatch.
 * Requirement 1.4: REGIONAL_MANAGER is permitted read and write access to all Outlets within their organizationId.
 * Requirement 1.5: SUPER_ADMIN is permitted read and write access to all Tenants, Organisations, and Outlets.
 * Requirement 1.6: Server-side isolation is enforced independently of client filtering.
 */
export function tenantIsolationMiddleware(req: Request, res: Response, next: NextFunction): void {
  const user = req.user;

  if (!user) {
    next(new AppError(401, 'AUTH_INVALID_TOKEN', 'User is not authenticated.'));
    return;
  }

  // 1. SUPER_ADMIN gets global access (Requirement 1.5)
  if (user.role === 'SUPER_ADMIN') {
    next();
    return;
  }

  // Extract resource tenant, organization, and outlet ids from the request.
  // We check bodies, query parameters, route params, or customized req.resource fields.
  const targetTenantId = req.body?.tenantId || req.query?.tenantId || req.params?.tenantId || (req as any).resource?.tenantId;
  const targetOrgId = req.body?.organizationId || req.query?.organizationId || req.params?.organizationId || (req as any).resource?.organizationId;
  const targetOutletId = req.body?.outletId || req.query?.outletId || req.params?.outletId || (req as any).resource?.outletId;

  // 2. Strict Tenant check: Any non-matching tenant is a violation (unless SUPER_ADMIN)
  if (targetTenantId && targetTenantId !== user.tenantId) {
    next(new AppError(403, 'ISOLATION_VIOLATION', 'Access denied. Cross-tenant access is forbidden.'));
    return;
  }

  // 3. REGIONAL_MANAGER or ORG_ADMIN: org-wide matching (Requirement 1.4)
  if (user.role === 'REGIONAL_MANAGER' || user.role === 'ORG_ADMIN') {
    if (targetOrgId && targetOrgId !== user.organizationId) {
      next(new AppError(403, 'ISOLATION_VIOLATION', 'Access denied. Organization mismatch.'));
      return;
    }
    next();
    return;
  }

  // 4. Strict Outlet check for lower roles (SUPERVISOR, SERVICE_AGENT, READ_ONLY_AUDITOR, etc.)
  if (targetOutletId && targetOutletId !== user.outletId) {
    next(new AppError(403, 'ISOLATION_VIOLATION', 'Access denied. Cross-outlet access is forbidden.'));
    return;
  }

  next();
}
