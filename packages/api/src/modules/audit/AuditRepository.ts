import { AuditLog } from '@carwash/shared';
import { InMemoryDb } from '../../repositories/InMemoryDb';

export class AuditRepository {
  /**
   * Appends an audit log entry.
   *
   * Requirement 13.2: Store AuditLog entries in an append-only data store.
   * No update or delete methods exist in this repository.
   */
  async create(entry: AuditLog): Promise<AuditLog> {
    InMemoryDb.auditLogs.push(entry);
    return entry;
  }

  /**
   * Queries audit logs with pagination and filters.
   *
   * Requirement 13.4: Support filtering by outletId, actionType, and dateRange.
   */
  async query(
    filters: {
      outletId?: string;
      actionType?: string;
      startDate?: Date;
      endDate?: Date;
    },
    pagination: { page: number; pageSize: number }
  ): Promise<{ data: AuditLog[]; totalCount: number }> {
    let logs = [...InMemoryDb.auditLogs];

    if (filters.outletId) {
      logs = logs.filter((log) => log.outletId === filters.outletId);
    }

    if (filters.actionType) {
      logs = logs.filter((log) => log.actionType === filters.actionType);
    }

    if (filters.startDate) {
      const startMs = filters.startDate.getTime();
      logs = logs.filter((log) => log.timestamp.toMillis() >= startMs);
    }

    if (filters.endDate) {
      const endMs = filters.endDate.getTime();
      logs = logs.filter((log) => log.timestamp.toMillis() <= endMs);
    }

    // Sort descending by timestamp by default
    logs.sort((a, b) => b.timestamp.toMillis() - a.timestamp.toMillis());

    const totalCount = logs.length;
    const startIndex = (pagination.page - 1) * pagination.pageSize;
    const paginatedData = logs.slice(startIndex, startIndex + pagination.pageSize);

    return {
      data: paginatedData,
      totalCount,
    };
  }
}
