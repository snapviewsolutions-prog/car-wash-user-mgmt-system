import { Customer, ConsentFlags } from '@carwash/shared';
import { InMemoryDb, createTimestamp } from '../../repositories/InMemoryDb';
import { isDatabaseEnabled, withPgClient } from '../../db/pgPool';
import { timestampFromDb, dateFromTimestamp } from '../../db/timestamp';

function mapCustomerRow(row: Record<string, unknown>): Customer {
  const consentUpdated = timestampFromDb(row.consent_updated_at as Date)!;
  return {
    customerId: String(row.customer_id),
    tenantId: String(row.tenant_id),
    organizationId: String(row.organization_id),
    outletId: String(row.outlet_id),
    name: String(row.name),
    phone: String(row.phone),
    consentFlags: {
      marketingConsent: Boolean(row.marketing_consent),
      dataRetentionConsent: Boolean(row.data_retention_consent),
      updatedAt: consentUpdated,
    },
    isAnonymised: Boolean(row.is_anonymised),
    anonymisedAt: timestampFromDb(row.anonymised_at as Date | null),
    createdBy: String(row.created_by),
    createdAt: timestampFromDb(row.created_at as Date)!,
    updatedAt: timestampFromDb(row.updated_at as Date)!,
  };
}

export class CustomerRepository {
  async findById(customerId: string): Promise<Customer | null> {
    if (!isDatabaseEnabled()) {
      return InMemoryDb.customers.get(customerId) || null;
    }
    const row = await withPgClient(async (c) => {
      const r = await c.query('SELECT * FROM customers WHERE customer_id = $1', [customerId]);
      return r.rows[0] as Record<string, unknown> | undefined;
    });
    return row ? mapCustomerRow(row) : null;
  }

  async findByPhoneAndOutlet(phone: string, outletId: string): Promise<Customer | null> {
    if (!isDatabaseEnabled()) {
      for (const c of InMemoryDb.customers.values()) {
        if (c.phone === phone && c.outletId === outletId) return c;
      }
      return null;
    }
    const row = await withPgClient(async (c) => {
      const r = await c.query('SELECT * FROM customers WHERE phone = $1 AND outlet_id = $2', [phone, outletId]);
      return r.rows[0] as Record<string, unknown> | undefined;
    });
    return row ? mapCustomerRow(row) : null;
  }

  async create(customer: Customer): Promise<Customer> {
    if (!isDatabaseEnabled()) {
      InMemoryDb.customers.set(customer.customerId, customer);
      return customer;
    }
    await withPgClient(async (c) => {
      await c.query(
        `INSERT INTO customers (
          customer_id, tenant_id, organization_id, outlet_id, name, phone,
          marketing_consent, data_retention_consent, consent_updated_at,
          is_anonymised, anonymised_at, created_by, created_at, updated_at
        ) VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14)`,
        [
          customer.customerId,
          customer.tenantId,
          customer.organizationId,
          customer.outletId,
          customer.name,
          customer.phone,
          customer.consentFlags.marketingConsent,
          customer.consentFlags.dataRetentionConsent,
          customer.consentFlags.updatedAt.toDate(),
          customer.isAnonymised,
          dateFromTimestamp(customer.anonymisedAt),
          customer.createdBy,
          customer.createdAt.toDate(),
          customer.updatedAt.toDate(),
        ],
      );
    });
    return customer;
  }

  async update(customerId: string, updates: Partial<Customer>): Promise<Customer | null> {
    if (!isDatabaseEnabled()) {
      const customer = await this.findById(customerId);
      if (!customer) return null;
      const updatedCustomer: Customer = { ...customer, ...updates, updatedAt: createTimestamp() };
      InMemoryDb.customers.set(customerId, updatedCustomer);
      return updatedCustomer;
    }

    const existing = await this.findById(customerId);
    if (!existing) return null;
    const merged: Customer = { ...existing, ...updates, updatedAt: createTimestamp() };

    await withPgClient(async (c) => {
      await c.query(
        `UPDATE customers SET
          tenant_id=$2, organization_id=$3, outlet_id=$4, name=$5, phone=$6,
          marketing_consent=$7, data_retention_consent=$8, consent_updated_at=$9,
          is_anonymised=$10, anonymised_at=$11, updated_at=$12
         WHERE customer_id=$1`,
        [
          merged.customerId,
          merged.tenantId,
          merged.organizationId,
          merged.outletId,
          merged.name,
          merged.phone,
          merged.consentFlags.marketingConsent,
          merged.consentFlags.dataRetentionConsent,
          merged.consentFlags.updatedAt.toDate(),
          merged.isAnonymised,
          dateFromTimestamp(merged.anonymisedAt),
          merged.updatedAt.toDate(),
        ],
      );
    });
    return merged;
  }

  async anonymise(customerId: string): Promise<Customer | null> {
    return this.update(customerId, {
      name: '[ANONYMISED]',
      phone: '0000000000',
      isAnonymised: true,
      anonymisedAt: createTimestamp(),
    });
  }

  async updateConsent(customerId: string, consentFlags: ConsentFlags): Promise<Customer | null> {
    return this.update(customerId, { consentFlags });
  }
}

export const customerRepositoryInstance = new CustomerRepository();
