import { AuditLog, AuditActionType, PaginatedResponse } from '@carwash/shared';
import { v4 as uuidv4 } from 'uuid';
import { AuditRepository } from './AuditRepository';
import { createTimestamp } from '../../repositories/InMemoryDb';
import { formatPaginatedResponse } from '../../shared/utils';

export class AuditService {
  private auditRepository = new AuditRepository();

  /**
   * Helper used by all other services to log critical system actions.
   *
   * Requirement 13.1: Log critical actions.
   * Requirement 13.3: Store unique auditId, userId, tenantId, organizationId, outletId, actionType, resourceId, timestamp, ipAddress.
   */
  async log(params: {
    tenantId: string;
    organizationId: string;
    outletId: string;
    userId: string;
    actionType: AuditActionType;
    resourceId: string;
    resourceType: string;
    metadata?: Record<string, unknown>;
    ipAddress: string;
  }): Promise<AuditLog> {
    const entry: AuditLog = {
      auditId: uuidv4(),
      tenantId: params.tenantId,
      organizationId: params.organizationId,
      outletId: params.outletId,
      userId: params.userId,
      actionType: params.actionType,
      resourceId: params.resourceId,
      resourceType: params.resourceType,
      metadata: params.metadata,
      ipAddress: params.ipAddress,
      timestamp: createTimestamp(),
    };

    return this.auditRepository.create(entry);
  }

  /**
   * Queries audit logs, guaranteeing fast response.
   *
   * Requirement 13.5: Returns results within 5 seconds for queries spanning up to 90 days.
   */
  async queryLogs(
    filters: {
      outletId?: string;
      actionType?: string;
      startDate?: Date;
      endDate?: Date;
    },
    pagination: { page: number; pageSize: number }
  ): Promise<PaginatedResponse<AuditLog>> {
    // Enforce default and maximum pagination boundaries
    const page = pagination.page || 1;
    const pageSize = Math.min(pagination.pageSize || 50, 200);

    const { data, totalCount } = await this.auditRepository.query(filters, { page, pageSize });
    return formatPaginatedResponse(data, page, pageSize, totalCount);
  }
}

// Export a singleton instance of AuditService for platform-wide logging
export const auditServiceInstance = new AuditService();
