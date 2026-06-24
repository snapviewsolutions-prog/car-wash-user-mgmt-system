-- Allow cancelling active washes without recording payment.

ALTER TABLE jobs DROP CONSTRAINT IF EXISTS jobs_status_check;

ALTER TABLE jobs
  ADD CONSTRAINT jobs_status_check
  CHECK (status IN ('Pending', 'Queued', 'InProgress', 'Completed', 'Cancelled'));

ALTER TABLE jobs
  ADD COLUMN IF NOT EXISTS cancelled_at TIMESTAMPTZ;

CREATE INDEX IF NOT EXISTS idx_jobs_cancelled
  ON jobs(enterprise_id, center_id, cancelled_at)
  WHERE status = 'Cancelled';
