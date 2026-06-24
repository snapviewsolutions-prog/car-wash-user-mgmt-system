-- Phase 6–8 extensions

ALTER TABLE wash_records
  ADD COLUMN IF NOT EXISTS vehicle_profile_id TEXT,
  ADD COLUMN IF NOT EXISTS treatment_completed_at TIMESTAMPTZ;

CREATE INDEX IF NOT EXISTS idx_washes_vehicle_profile ON wash_records(vehicle_profile_id);

ALTER TABLE image_records
  ADD COLUMN IF NOT EXISTS segment_id TEXT;

CREATE INDEX IF NOT EXISTS idx_images_segment ON image_records(wash_id, segment_id);

ALTER TABLE wash_records
  ADD COLUMN IF NOT EXISTS last_notification_at TIMESTAMPTZ;
