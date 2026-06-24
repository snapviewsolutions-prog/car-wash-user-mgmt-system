CREATE EXTENSION IF NOT EXISTS "pgcrypto";

CREATE TABLE enterprises (
  enterprise_id   TEXT PRIMARY KEY,
  name            TEXT NOT NULL,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE centers (
  center_id       TEXT PRIMARY KEY,
  enterprise_id   TEXT NOT NULL REFERENCES enterprises(enterprise_id),
  name            TEXT NOT NULL,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_centers_enterprise ON centers(enterprise_id);

CREATE TABLE bays (
  bay_id          TEXT PRIMARY KEY,
  center_id       TEXT NOT NULL REFERENCES centers(center_id),
  enterprise_id   TEXT NOT NULL REFERENCES enterprises(enterprise_id),
  label           TEXT NOT NULL,
  is_active       BOOLEAN NOT NULL DEFAULT TRUE,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_bays_center ON bays(center_id);
CREATE INDEX idx_bays_enterprise ON bays(enterprise_id);

CREATE TABLE users (
  user_id         TEXT PRIMARY KEY,
  enterprise_id   TEXT NOT NULL REFERENCES enterprises(enterprise_id),
  email           TEXT NOT NULL,
  display_name    TEXT NOT NULL,
  password_hash   TEXT NOT NULL,
  role            TEXT NOT NULL CHECK (role IN ('OWNER', 'SUPERVISOR', 'TECHNICIAN')),
  center_id       TEXT REFERENCES centers(center_id),
  is_active       BOOLEAN NOT NULL DEFAULT TRUE,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (enterprise_id, email)
);

CREATE INDEX idx_users_enterprise ON users(enterprise_id);
CREATE INDEX idx_users_center ON users(center_id);

CREATE TABLE vehicles (
  vehicle_id            TEXT PRIMARY KEY,
  enterprise_id         TEXT NOT NULL REFERENCES enterprises(enterprise_id),
  center_id               TEXT REFERENCES centers(center_id),
  registration_number     TEXT NOT NULL,
  make                    TEXT,
  model                   TEXT,
  color                   TEXT,
  created_at              TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (enterprise_id, registration_number)
);

CREATE INDEX idx_vehicles_enterprise ON vehicles(enterprise_id);
CREATE INDEX idx_vehicles_registration ON vehicles(enterprise_id, registration_number);

CREATE TABLE jobs (
  job_id          TEXT PRIMARY KEY,
  enterprise_id   TEXT NOT NULL REFERENCES enterprises(enterprise_id),
  center_id       TEXT NOT NULL REFERENCES centers(center_id),
  bay_id          TEXT REFERENCES bays(bay_id),
  vehicle_id      TEXT NOT NULL REFERENCES vehicles(vehicle_id),
  technician_id   TEXT REFERENCES users(user_id),
  status          TEXT NOT NULL DEFAULT 'Pending'
                  CHECK (status IN ('Pending', 'InProgress', 'Completed')),
  price           NUMERIC(12, 2),
  started_at      TIMESTAMPTZ,
  completed_at    TIMESTAMPTZ,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_jobs_enterprise ON jobs(enterprise_id);
CREATE INDEX idx_jobs_center_status ON jobs(center_id, status);
CREATE INDEX idx_jobs_vehicle ON jobs(vehicle_id);

CREATE TABLE job_images (
  image_id        TEXT PRIMARY KEY,
  job_id          TEXT NOT NULL REFERENCES jobs(job_id) ON DELETE CASCADE,
  enterprise_id   TEXT NOT NULL REFERENCES enterprises(enterprise_id),
  vehicle_id      TEXT NOT NULL REFERENCES vehicles(vehicle_id),
  storage_key     TEXT NOT NULL,
  segment         TEXT NOT NULL,
  byte_size       BIGINT NOT NULL DEFAULT 0,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_job_images_job ON job_images(job_id);
CREATE INDEX idx_job_images_vehicle_created ON job_images(vehicle_id, created_at);

CREATE TABLE notification_events (
  event_id        TEXT PRIMARY KEY,
  enterprise_id   TEXT NOT NULL REFERENCES enterprises(enterprise_id),
  job_id          TEXT REFERENCES jobs(job_id) ON DELETE SET NULL,
  channel         TEXT NOT NULL,
  recipient       TEXT NOT NULL,
  payload         JSONB NOT NULL DEFAULT '{}',
  status          TEXT NOT NULL DEFAULT 'pending',
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_notification_events_enterprise ON notification_events(enterprise_id);

CREATE TABLE analytics_snapshots (
  snapshot_id     TEXT PRIMARY KEY,
  enterprise_id   TEXT NOT NULL REFERENCES enterprises(enterprise_id),
  center_id       TEXT REFERENCES centers(center_id),
  period_start    TIMESTAMPTZ NOT NULL,
  period_end      TIMESTAMPTZ NOT NULL,
  metric_type     TEXT NOT NULL,
  payload         JSONB NOT NULL DEFAULT '{}',
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_analytics_snapshots_enterprise ON analytics_snapshots(enterprise_id, metric_type);
