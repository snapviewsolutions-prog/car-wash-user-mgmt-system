import {
  User,
  Customer,
  Vehicle,
  WashRecord,
  ImageRecord,
  AuditLog,
  PricingRule,
  Timestamp,
  VehicleProfile,
  VehicleProfileMedia,
  TreatmentSession,
  NotificationAttempt,
  RetentionJob,
} from '@carwash/shared';

// Helper to create a serializable mock Timestamp
export function createTimestamp(date: Date = new Date()): Timestamp {
  const ms = date.getTime();
  return {
    seconds: Math.floor(ms / 1000),
    nanoseconds: (ms % 1000) * 1000000,
    toDate: () => date,
    toMillis: () => ms,
  };
}

class InMemoryDbClass {
  public users: Map<string, User> = new Map();
  public customers: Map<string, Customer> = new Map();
  public vehicles: Map<string, Vehicle> = new Map();
  public washes: Map<string, WashRecord> = new Map();
  public images: Map<string, ImageRecord> = new Map();
  public auditLogs: AuditLog[] = [];
  public pricingRules: Map<string, PricingRule> = new Map();
  public revokedTokens: Set<string> = new Set(); // For refresh tokens
  public vehicleProfiles: Map<string, VehicleProfile> = new Map();
  public vehicleProfileMedia: Map<string, VehicleProfileMedia> = new Map();
  public treatmentSessions: Map<string, TreatmentSession> = new Map();
  public notificationAttempts: Map<string, NotificationAttempt> = new Map();
  public retentionJobs: Map<string, RetentionJob> = new Map();

  public clearAll(): void {
    this.users.clear();
    this.customers.clear();
    this.vehicles.clear();
    this.washes.clear();
    this.images.clear();
    this.auditLogs = [];
    this.pricingRules.clear();
    this.revokedTokens.clear();
    this.vehicleProfiles.clear();
    this.vehicleProfileMedia.clear();
    this.treatmentSessions.clear();
    this.notificationAttempts.clear();
    this.retentionJobs.clear();
  }
}

export const InMemoryDb = new InMemoryDbClass();
