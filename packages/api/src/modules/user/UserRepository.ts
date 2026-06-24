import { User } from '@carwash/shared';
import { InMemoryDb, createTimestamp } from '../../repositories/InMemoryDb';
import { isDatabaseEnabled, withPgClient } from '../../db/pgPool';
import { timestampFromDb, dateFromTimestamp } from '../../db/timestamp';

function mapUserRow(row: Record<string, unknown>): User {
  return {
    userId: String(row.user_id),
    tenantId: String(row.tenant_id),
    organizationId: String(row.organization_id),
    outletId: String(row.outlet_id),
    email: String(row.email),
    displayName: String(row.display_name),
    passwordHash: row.password_hash ? String(row.password_hash) : undefined,
    role: row.role as User['role'],
    isActive: Boolean(row.is_active),
    revokedAt: timestampFromDb(row.revoked_at as Date | null),
    lastLoginAt: timestampFromDb(row.last_login_at as Date | null),
    cognitoSub: row.cognito_sub ? String(row.cognito_sub) : undefined,
    customerId: row.customer_id ? String(row.customer_id) : undefined,
    createdBy: String(row.created_by),
    createdAt: timestampFromDb(row.created_at as Date)!,
    updatedAt: timestampFromDb(row.updated_at as Date)!,
  };
}

export class UserRepository {
  async findById(userId: string): Promise<User | null> {
    if (!isDatabaseEnabled()) {
      return InMemoryDb.users.get(userId) || null;
    }
    const row = await withPgClient(async (c) => {
      const r = await c.query('SELECT * FROM users WHERE user_id = $1', [userId]);
      return r.rows[0] as Record<string, unknown> | undefined;
    });
    return row ? mapUserRow(row) : null;
  }

  async findByEmail(email: string): Promise<User | null> {
    if (!isDatabaseEnabled()) {
      const emailLower = email.toLowerCase();
      for (const user of InMemoryDb.users.values()) {
        if (user.email.toLowerCase() === emailLower) return user;
      }
      return null;
    }
    const row = await withPgClient(async (c) => {
      const r = await c.query('SELECT * FROM users WHERE LOWER(email) = LOWER($1)', [email]);
      return r.rows[0] as Record<string, unknown> | undefined;
    });
    return row ? mapUserRow(row) : null;
  }

  async findByCognitoSub(cognitoSub: string): Promise<User | null> {
    if (!isDatabaseEnabled()) {
      for (const user of InMemoryDb.users.values()) {
        if (user.cognitoSub === cognitoSub) return user;
      }
      return null;
    }
    const row = await withPgClient(async (c) => {
      const r = await c.query('SELECT * FROM users WHERE cognito_sub = $1', [cognitoSub]);
      return r.rows[0] as Record<string, unknown> | undefined;
    });
    return row ? mapUserRow(row) : null;
  }

  async create(user: User): Promise<User> {
    if (!isDatabaseEnabled()) {
      InMemoryDb.users.set(user.userId, user);
      return user;
    }
    await withPgClient(async (c) => {
      await c.query(
        `INSERT INTO users (
          user_id, tenant_id, organization_id, outlet_id, email, display_name,
          password_hash, role, is_active, revoked_at, last_login_at, cognito_sub,
          customer_id, created_by, created_at, updated_at
        ) VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16)`,
        [
          user.userId,
          user.tenantId,
          user.organizationId,
          user.outletId,
          user.email,
          user.displayName,
          user.passwordHash ?? null,
          user.role,
          user.isActive,
          dateFromTimestamp(user.revokedAt),
          dateFromTimestamp(user.lastLoginAt),
          user.cognitoSub ?? null,
          user.customerId ?? null,
          user.createdBy,
          user.createdAt.toDate(),
          user.updatedAt.toDate(),
        ],
      );
    });
    return user;
  }

  async update(userId: string, updates: Partial<User>): Promise<User | null> {
    if (!isDatabaseEnabled()) {
      const user = await this.findById(userId);
      if (!user) return null;
      const updatedUser: User = { ...user, ...updates, updatedAt: createTimestamp() };
      InMemoryDb.users.set(userId, updatedUser);
      return updatedUser;
    }

    const existing = await this.findById(userId);
    if (!existing) return null;
    const merged: User = { ...existing, ...updates, updatedAt: createTimestamp() };

    await withPgClient(async (c) => {
      await c.query(
        `UPDATE users SET
          tenant_id=$2, organization_id=$3, outlet_id=$4, email=$5, display_name=$6,
          password_hash=$7, role=$8, is_active=$9, revoked_at=$10, last_login_at=$11,
          cognito_sub=$12, customer_id=$13, updated_at=$14
         WHERE user_id=$1`,
        [
          merged.userId,
          merged.tenantId,
          merged.organizationId,
          merged.outletId,
          merged.email,
          merged.displayName,
          merged.passwordHash ?? null,
          merged.role,
          merged.isActive,
          dateFromTimestamp(merged.revokedAt),
          dateFromTimestamp(merged.lastLoginAt),
          merged.cognitoSub ?? null,
          merged.customerId ?? null,
          merged.updatedAt.toDate(),
        ],
      );
    });
    return merged;
  }

  async setRevoked(userId: string, isRevoked: boolean): Promise<User | null> {
    const revokedAt = isRevoked ? createTimestamp() : undefined;
    return this.update(userId, { isActive: !isRevoked, revokedAt });
  }
}
