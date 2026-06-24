-- Queue scheduling: delivery deadlines and Queued status.

ALTER TABLE jobs DROP CONSTRAINT IF EXISTS jobs_status_check;

ALTER TABLE jobs
  ADD CONSTRAINT jobs_status_check
  CHECK (status IN ('Pending', 'Queued', 'InProgress', 'Completed'));

ALTER TABLE jobs
  ADD COLUMN IF NOT EXISTS requested_delivery_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS expected_delivery_at TIMESTAMPTZ;

CREATE INDEX IF NOT EXISTS idx_jobs_center_queue
  ON jobs (center_id, status, expected_delivery_at);
