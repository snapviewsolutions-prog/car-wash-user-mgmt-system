-- Payment details recorded when a job is marked completed.

ALTER TABLE jobs
  ADD COLUMN IF NOT EXISTS payment_method TEXT
    CHECK (payment_method IS NULL OR payment_method IN ('Cash', 'UPI', 'UPI+Cash')),
  ADD COLUMN IF NOT EXISTS amount_paid NUMERIC(12, 2),
  ADD COLUMN IF NOT EXISTS cash_amount NUMERIC(12, 2),
  ADD COLUMN IF NOT EXISTS upi_amount NUMERIC(12, 2);

CREATE INDEX IF NOT EXISTS idx_jobs_payment_method
  ON jobs(enterprise_id, payment_method, completed_at)
  WHERE status = 'Completed';
