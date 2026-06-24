-- Phase 6–9 schema extensions

ALTER TABLE vehicle_profiles
  ADD COLUMN IF NOT EXISTS display_plate TEXT;

UPDATE vehicle_profiles SET display_plate = plate_normalized WHERE display_plate IS NULL;

ALTER TABLE treatment_sessions
  ADD COLUMN IF NOT EXISTS scratch_assessment_json JSONB,
  ADD COLUMN IF NOT EXISTS recommendations_json JSONB;

ALTER TABLE retention_jobs
  ADD COLUMN IF NOT EXISTS processed BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS wash_id TEXT,
  ADD COLUMN IF NOT EXISTS image_id TEXT;

CREATE INDEX IF NOT EXISTS idx_retention_jobs_due ON retention_jobs(delete_after_utc) WHERE processed = FALSE;
