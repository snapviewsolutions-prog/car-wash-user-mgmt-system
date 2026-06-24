import { DynamoDBClient, QueryCommand } from '@aws-sdk/client-dynamodb';
import { unmarshall } from '@aws-sdk/util-dynamodb';
import {
  DEFAULT_TENANT_FEATURE_FLAGS,
  parseTenantFeatureFlags,
  type TenantFeatureFlags,
} from '@carwash/shared';
import { discoveryRegistry } from '../modules/discovery/DiscoveryRegistry';
import type { AuthContext } from '../middleware/authGuard';

interface TenantRegistryRow {
  tenantCode: string;
  tenantId?: string;
  analyzePlateEnabled?: boolean;
  analyzeBodyEnabled?: boolean;
}

/**
 * Resolves tenant feature flags for API enforcement.
 * Production: DynamoDB tenant registry (GSI on tenantId).
 * Local dev: in-memory discovery registry seeded at startup.
 */
export class TenantPolicyService {
  private dynamo: DynamoDBClient | null;
  private tableName: string;
  private tenantIdIndex: string;

  constructor() {
    this.tableName = process.env.TENANT_REGISTRY_TABLE?.trim() ?? '';
    this.tenantIdIndex = process.env.TENANT_REGISTRY_TENANT_ID_INDEX?.trim() || 'TenantIdIndex';
    this.dynamo = this.tableName ? new DynamoDBClient({}) : null;
  }

  async getForAuth(auth: AuthContext): Promise<TenantFeatureFlags> {
    return this.getByTenantId(auth.tenantId);
  }

  async getByTenantId(tenantId: string): Promise<TenantFeatureFlags> {
    if (process.env.NODE_ENV === 'test') {
      return { analyzePlateEnabled: true, analyzeBodyEnabled: true };
    }

    if (this.dynamo && this.tableName) {
      const fromAws = await this.loadFromDynamo(tenantId);
      if (fromAws) return fromAws;
    }
    return this.loadFromDiscoveryRegistry(tenantId) ?? DEFAULT_TENANT_FEATURE_FLAGS;
  }

  private loadFromDiscoveryRegistry(tenantId: string): TenantFeatureFlags | null {
    for (const entry of discoveryRegistry.list()) {
      if (entry.tenantId === tenantId) {
        return parseTenantFeatureFlags(entry);
      }
    }
    return null;
  }

  private async loadFromDynamo(tenantId: string): Promise<TenantFeatureFlags | null> {
    if (!this.dynamo) return null;

    const result = await this.dynamo.send(
      new QueryCommand({
        TableName: this.tableName,
        IndexName: this.tenantIdIndex,
        KeyConditionExpression: 'tenantId = :tid',
        ExpressionAttributeValues: { ':tid': { S: tenantId } },
        Limit: 1,
      }),
    );

    const item = result.Items?.[0];
    if (!item) return null;

    const row = unmarshall(item) as TenantRegistryRow;
    return parseTenantFeatureFlags(row);
  }
}

export const tenantPolicyServiceInstance = new TenantPolicyService();
