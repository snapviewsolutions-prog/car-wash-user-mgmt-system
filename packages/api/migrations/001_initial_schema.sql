-- Phase 3: operational PostgreSQL schema (RDS target)
-- Run via `npm run migrate` when DATABASE_URL is set.

CREATE TABLE IF NOT EXISTS users (
  user_id           TEXT PRIMARY KEY,
  tenant_id         TEXT NOT NULL,
  organization_id   TEXT NOT NULL,
  outlet_id         TEXT NOT NULL,
  email             TEXT NOT NULL UNIQUE,
  display_name      TEXT NOT NULL,
  password_hash     TEXT,
  role              TEXT NOT NULL,
  is_active         BOOLEAN NOT NULL DEFAULT TRUE,
  revoked_at        TIMESTAMPTZ,
  last_login_at     TIMESTAMPTZ,
  cognito_sub       TEXT UNIQUE,
  customer_id       TEXT,
  created_by        TEXT NOT NULL,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_users_cognito_sub ON users(cognito_sub);
CREATE INDEX IF NOT EXISTS idx_users_tenant ON users(tenant_id);

CREATE TABLE IF NOT EXISTS customers (
  customer_id       TEXT PRIMARY KEY,
  tenant_id         TEXT NOT NULL,
  organization_id   TEXT NOT NULL,
  outlet_id         TEXT NOT NULL,
  name              TEXT NOT NULL,
  phone             TEXT NOT NULL,
  marketing_consent BOOLEAN NOT NULL DEFAULT FALSE,
  data_retention_consent BOOLEAN NOT NULL DEFAULT FALSE,
  consent_updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  is_anonymised     BOOLEAN NOT NULL DEFAULT FALSE,
  anonymised_at     TIMESTAMPTZ,
  created_by        TEXT NOT NULL,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_customers_outlet_phone ON customers(outlet_id, phone);

CREATE TABLE IF NOT EXISTS vehicles (
  vehicle_id        TEXT PRIMARY KEY,
  tenant_id         TEXT NOT NULL,
  organization_id   TEXT NOT NULL,
  outlet_id         TEXT NOT NULL,
  customer_id       TEXT NOT NULL REFERENCES customers(customer_id),
  plate_number      TEXT NOT NULL,
  category          TEXT NOT NULL,
  make              TEXT,
  model             TEXT,
  created_by        TEXT NOT NULL,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_vehicles_plate ON vehicles(plate_number);

CREATE TABLE IF NOT EXISTS wash_records (
  wash_id           TEXT PRIMARY KEY,
  tenant_id         TEXT NOT NULL,
  organization_id   TEXT NOT NULL,
  outlet_id         TEXT NOT NULL,
  vehicle_id        TEXT NOT NULL,
  customer_id       TEXT NOT NULL,
  plate_number      TEXT NOT NULL,
  vehicle_category  TEXT NOT NULL,
  service_type      TEXT NOT NULL,
  assigned_staff    TEXT NOT NULL,
  status            TEXT NOT NULL,
  price             NUMERIC(12, 2) NOT NULL,
  payment_method    TEXT,
  amount_paid       NUMERIC(12, 2),
  start_time        TIMESTAMPTZ,
  end_time          TIMESTAMPTZ,
  cancelled_at      TIMESTAMPTZ,
  deadline          TIMESTAMPTZ NOT NULL,
  deadline_warning  BOOLEAN NOT NULL DEFAULT FALSE,
  remarks           TEXT,
  notification_sent_at TIMESTAMPTZ,
  notification_outcome TEXT,
  image_ids         JSONB NOT NULL DEFAULT '[]',
  created_by        TEXT NOT NULL,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_washes_outlet_status ON wash_records(outlet_id, status);

CREATE TABLE IF NOT EXISTS image_records (
  image_id          TEXT PRIMARY KEY,
  tenant_id         TEXT NOT NULL,
  organization_id   TEXT NOT NULL,
  outlet_id         TEXT NOT NULL,
  wash_id           TEXT NOT NULL,
  customer_id       TEXT NOT NULL,
  captured_by       TEXT,
  device_id         TEXT,
  image_category    TEXT NOT NULL,
  checksum          TEXT NOT NULL,
  storage_file_id   TEXT,
  processing_status TEXT,
  retention_expiry  TIMESTAMPTZ,
  is_deleted        BOOLEAN NOT NULL DEFAULT FALSE,
  deleted_at        TIMESTAMPTZ,
  deleted_by        TEXT,
  file_size         BIGINT,
  storage_uri       TEXT,
  model_version     TEXT,
  processing_timestamp TIMESTAMPTZ,
  confidence_score  DOUBLE PRECISION,
  processing_id     TEXT,
  car_number        TEXT,
  car_type          TEXT,
  car_color         TEXT,
  car_make_model    TEXT,
  visible_damage    TEXT,
  quality_summary   TEXT,
  interior_items    TEXT,
  created_by        TEXT NOT NULL,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_images_wash_checksum ON image_records(wash_id, checksum);

CREATE TABLE IF NOT EXISTS audit_logs (
  audit_id          TEXT PRIMARY KEY,
  tenant_id         TEXT NOT NULL,
  organization_id   TEXT NOT NULL,
  outlet_id         TEXT NOT NULL,
  user_id           TEXT NOT NULL,
  action_type       TEXT NOT NULL,
  resource_id       TEXT NOT NULL,
  resource_type     TEXT NOT NULL,
  metadata          JSONB,
  ip_address        TEXT NOT NULL,
  timestamp         TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS pricing_rules (
  rule_id           TEXT PRIMARY KEY,
  tenant_id         TEXT NOT NULL,
  organization_id   TEXT NOT NULL,
  outlet_id         TEXT NOT NULL,
  vehicle_category  TEXT NOT NULL,
  service_type      TEXT NOT NULL,
  price             NUMERIC(12, 2) NOT NULL,
  is_active         BOOLEAN NOT NULL DEFAULT TRUE,
  created_by        TEXT NOT NULL,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS revoked_refresh_tokens (
  token_hash        TEXT PRIMARY KEY,
  revoked_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Phase 3 new tables
CREATE TABLE IF NOT EXISTS device_enrollments (
  enrollment_id     TEXT PRIMARY KEY,
  customer_id       TEXT NOT NULL,
  tenant_id         TEXT NOT NULL,
  device_fingerprint_hash TEXT NOT NULL,
  biometric_enabled BOOLEAN NOT NULL DEFAULT FALSE,
  enrolled_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  user_id           TEXT,
  UNIQUE (customer_id, device_fingerprint_hash)
);

CREATE TABLE IF NOT EXISTS vehicle_profiles (
  profile_id        TEXT PRIMARY KEY,
  customer_id       TEXT NOT NULL,
  tenant_id         TEXT NOT NULL,
  plate_normalized  TEXT NOT NULL,
  outlet_id         TEXT NOT NULL,
  vehicle_id        TEXT,
  blob_prefix       TEXT NOT NULL,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (customer_id, plate_normalized)
);

CREATE TABLE IF NOT EXISTS vehicle_profile_media (
  media_id          TEXT PRIMARY KEY,
  profile_id        TEXT NOT NULL REFERENCES vehicle_profiles(profile_id),
  segment_id        TEXT NOT NULL,
  storage_key       TEXT NOT NULL,
  capture_order     INT NOT NULL DEFAULT 0,
  hf_job_id         TEXT,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS treatment_sessions (
  session_id        TEXT PRIMARY KEY,
  wash_id           TEXT NOT NULL,
  supervisor_id     TEXT NOT NULL,
  customer_sign_off_storage_key TEXT,
  recommendation_json_version TEXT,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS notification_attempts (
  attempt_id        TEXT PRIMARY KEY,
  wash_id           TEXT NOT NULL,
  channel           TEXT NOT NULL,
  provider_message_id TEXT,
  status            TEXT NOT NULL,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS retention_jobs (
  job_id            TEXT PRIMARY KEY,
  resource_type     TEXT NOT NULL,
  storage_key       TEXT NOT NULL,
  delete_after_utc  TIMESTAMPTZ NOT NULL,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
