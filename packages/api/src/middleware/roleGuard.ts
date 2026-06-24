import { Request, Response, NextFunction } from 'express';
import { Role, ROLE_HIERARCHY } from '@carwash/shared';
import { AppError } from '../shared/errors';

/**
 * Role-Based Access Control Middleware Factory.
 *
 * Requirement 3.1: Enforce role hierarchy: SUPER_ADMIN > ORG_ADMIN > REGIONAL_MANAGER > OUTLET_MANAGER > SUPERVISOR > SERVICE_AGENT > READ_ONLY_AUDITOR.
 * Requirement 3.2: Evaluate permissions server-side on every request.
 * Requirement 3.3: Returns HTTP 403 (RBAC_INSUFFICIENT_ROLE) if the user's role is insufficient.
 */
export function roleGuard(minimumRole: Role) {
  return (req: Request, res: Response, next: NextFunction): void => {
    const user = req.user;

    if (!user) {
      next(new AppError(401, 'AUTH_INVALID_TOKEN', 'User is not authenticated.'));
      return;
    }

    const userRoleIndex = ROLE_HIERARCHY.indexOf(user.role);
    const minRoleIndex = ROLE_HIERARCHY.indexOf(minimumRole);

    if (userRoleIndex === -1 || minRoleIndex === -1) {
      next(new AppError(500, 'RBAC_CONFIGURATION_ERROR', 'Unknown or misconfigured user role.'));
      return;
    }

    if (userRoleIndex < minRoleIndex) {
      next(
        new AppError(
          403,
          'RBAC_INSUFFICIENT_ROLE',
          `Access denied. Role ${minimumRole} or above is required (current: ${user.role}).`
        )
      );
      return;
    }

    next();
  };
}
