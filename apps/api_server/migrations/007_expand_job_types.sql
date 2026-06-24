-- Expand allowed job_type values for service recommendations.
ALTER TABLE jobs DROP CONSTRAINT IF EXISTS jobs_job_type_check;

ALTER TABLE jobs
  ADD CONSTRAINT jobs_job_type_check
  CHECK (
    job_type IS NULL OR job_type IN (
      'Full Wash',
      'Body Wash',
      'Polish & Wax',
      'Interior Deep Clean'
    )
  );
