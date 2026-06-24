-- Snapshot vehicle attributes and job type on each job for analytics
-- (revenue per user, breakdowns by make/model/color/service type).

ALTER TABLE jobs
  ADD COLUMN IF NOT EXISTS vehicle_make TEXT,
  ADD COLUMN IF NOT EXISTS vehicle_model TEXT,
  ADD COLUMN IF NOT EXISTS vehicle_color TEXT,
  ADD COLUMN IF NOT EXISTS job_type TEXT
    CHECK (job_type IS NULL OR job_type IN ('Full Wash', 'Body Wash'));

-- Backfill from linked vehicles for existing rows.
UPDATE jobs j
SET vehicle_make = COALESCE(j.vehicle_make, v.make),
    vehicle_model = COALESCE(j.vehicle_model, v.model),
    vehicle_color = COALESCE(j.vehicle_color, v.color)
FROM vehicles v
WHERE j.vehicle_id = v.vehicle_id;

UPDATE jobs
SET job_type = 'Full Wash'
WHERE job_type IS NULL;

CREATE INDEX IF NOT EXISTS idx_jobs_analytics_job_type
  ON jobs(enterprise_id, job_type, completed_at)
  WHERE status = 'Completed';

CREATE INDEX IF NOT EXISTS idx_jobs_analytics_vehicle_make
  ON jobs(enterprise_id, vehicle_make, completed_at)
  WHERE status = 'Completed';
