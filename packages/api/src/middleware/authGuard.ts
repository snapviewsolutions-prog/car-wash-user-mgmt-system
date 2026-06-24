import { Request, Response, NextFunction } from 'express';
import jwt from 'jsonwebtoken';
import { Role, User } from '@carwash/shared';
import { AppError } from '../shared/errors';
import { UserRepository } from '../modules/user/UserRepository';
import { isCognitoAuthConfigured, jwtHeaderAlg, verifyCognitoBearerToken } from '../auth/cognitoJwt';
import { assertCognitoClaimsMatchUser, extractCognitoAuthClaims } from '../auth/cognitoClaims';

export interface AuthContext {
  userId: string;
  tenantId: string;
  organizationId: string;
  outletId: string;
  role: Role;
  customerId?: string;
}

declare global {
  namespace Express {
    interface Request {
      user?: AuthContext;
    }
  }
}

const userRepository = new UserRepository();

// In-memory or database function reference to check user/session revocation.
// We can export and reassign this for mocking in unit/property tests.
export let isUserRevoked = async (userId: string): Promise<boolean> => {
  const user = await userRepository.findById(userId);
  if (!user) return false; // Default to false if user not seeded (for raw property tests)
  return !user.isActive || !!user.revokedAt;
};

export function setRevocationChecker(checker: (userId: string) => Promise<boolean>): void {
  isUserRevoked = checker;
}

function contextFromUser(u: User): AuthContext {
  return {
    userId: u.userId,
    tenantId: u.tenantId,
    organizationId: u.organizationId,
    outletId: u.outletId,
    role: u.role,
    ...(u.customerId ? { customerId: u.customerId } : {}),
  };
}

/**
 * Authenticates Bearer tokens in **dual-mode**:
 * - **Legacy** HS256 API-issued JWT (`JWT_SECRET`) for kiosk/demo flows (Part P1.3 deprecation path).
 * - **Amazon Cognito** RS256 (JWKS) when `COGNITO_USER_POOL_ID` + `COGNITO_REGION` are set — loads `req.user`
 *   from provisioned rows matched by Cognito `sub` (fail-closed if not provisioned).
 */
export async function authGuard(req: Request, res: Response, next: NextFunction): Promise<void> {
  const authHeader = req.headers.authorization;

  if (!authHeader || !authHeader.startsWith('Bearer ')) {
    next(new AppError(401, 'AUTH_INVALID_TOKEN', 'Missing or malformed Authorization header.'));
    return;
  }

  const token = authHeader.split(' ')[1];
  const alg = jwtHeaderAlg(token);
  const useCognito = isCognitoAuthConfigured() && alg === 'RS256';

  if (useCognito) {
    try {
      const payload = await verifyCognitoBearerToken(token);
      const sub = payload.sub;
      if (!sub || typeof sub !== 'string') {
        next(new AppError(401, 'AUTH_INVALID_TOKEN', 'Cognito token missing sub claim.'));
        return;
      }

      const jwtClaims = extractCognitoAuthClaims(payload);

      const user = await userRepository.findByCognitoSub(sub);
      if (!user) {
        next(
          new AppError(
            403,
            'AUTH_USER_NOT_PROVISIONED',
            'User is authenticated with Cognito but has not been provisioned in the application database.',
          ),
        );
        return;
      }

      try {
        assertCognitoClaimsMatchUser(jwtClaims, user);
      } catch (err: unknown) {
        const msg = err instanceof Error ? err.message : 'Cognito claims mismatch.';
        next(new AppError(403, 'AUTH_CLAIMS_MISMATCH', msg));
        return;
      }

      const revoked = await isUserRevoked(user.userId);
      if (revoked) {
        next(new AppError(401, 'AUTH_SESSION_REVOKED', 'Session has been revoked by an administrator.'));
        return;
      }

      req.user = {
        ...contextFromUser(user),
        ...(jwtClaims.role ? { role: jwtClaims.role } : {}),
        ...(jwtClaims.customerId && !user.customerId ? { customerId: jwtClaims.customerId } : {}),
      };
      next();
      return;
    } catch (err: unknown) {
      const msg = err instanceof Error ? err.message : 'Invalid Cognito token.';
      const code = typeof err === 'object' && err !== null && 'code' in err ? (err as { code?: unknown }).code : '';
      const expired =
        (typeof msg === 'string' && msg.toLowerCase().includes('expired')) || code === 'ERR_JWT_EXPIRED';
      if (expired) {
        next(new AppError(401, 'AUTH_INVALID_TOKEN', 'Session has expired. Please log in again.'));
        return;
      }
      next(new AppError(401, 'AUTH_INVALID_TOKEN', msg));
      return;
    }
  }

  const jwtSecret = process.env.JWT_SECRET || 'test-secret-key-at-least-thirty-two-chars-long';

  try {
    const decoded = jwt.verify(token, jwtSecret) as any;

    if (!decoded.userId || !decoded.tenantId || !decoded.organizationId || !decoded.outletId || !decoded.role) {
      next(new AppError(401, 'AUTH_INVALID_TOKEN', 'Token payload is incomplete.'));
      return;
    }

    const revoked = await isUserRevoked(decoded.userId);
    if (revoked) {
      next(new AppError(401, 'AUTH_SESSION_REVOKED', 'Session has been revoked by an administrator.'));
      return;
    }

    req.user = {
      userId: decoded.userId,
      tenantId: decoded.tenantId,
      organizationId: decoded.organizationId,
      outletId: decoded.outletId,
      role: decoded.role as Role,
      ...(typeof decoded.customerId === 'string' ? { customerId: decoded.customerId } : {}),
    };

    next();
  } catch (err: unknown) {
    const name = err instanceof Error ? err.name : '';
    if (name === 'TokenExpiredError') {
      next(new AppError(401, 'AUTH_INVALID_TOKEN', 'Session has expired. Please log in again.'));
    } else {
      next(new AppError(401, 'AUTH_INVALID_TOKEN', 'Invalid authentication token.'));
    }
  }
}
