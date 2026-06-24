-- Vehicle body type for pricing and analytics.

ALTER TABLE vehicles
  ADD COLUMN IF NOT EXISTS vehicle_type TEXT;

ALTER TABLE jobs
  ADD COLUMN IF NOT EXISTS vehicle_type TEXT;

UPDATE jobs j
SET vehicle_type = COALESCE(j.vehicle_type, v.vehicle_type)
FROM vehicles v
WHERE j.vehicle_id = v.vehicle_id
  AND j.vehicle_type IS NULL
  AND v.vehicle_type IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_jobs_vehicle_type
  ON jobs(enterprise_id, vehicle_type, completed_at)
  WHERE status = 'Completed';
