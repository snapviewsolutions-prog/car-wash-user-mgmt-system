-- Demo vehicles and completed jobs for analytics verification (Phase 8).
-- Uses relative timestamps so jobs always fall in the current day/week window.

INSERT INTO vehicles (
  vehicle_id,
  enterprise_id,
  center_id,
  registration_number,
  make,
  model
)
VALUES
  (
    'demo-analytics-vehicle-1',
    'demo-enterprise',
    'demo-center-1',
    'ANALYTICS-DEMO-1',
    'Maruti',
    'Swift'
  ),
  (
    'demo-analytics-vehicle-2',
    'demo-enterprise',
    'demo-center-1',
    'ANALYTICS-DEMO-2',
    'Hyundai',
    'i20'
  )
ON CONFLICT (vehicle_id) DO NOTHING;

INSERT INTO jobs (
  job_id,
  enterprise_id,
  center_id,
  bay_id,
  vehicle_id,
  technician_id,
  status,
  price,
  started_at,
  completed_at,
  created_at
)
VALUES
  (
    'demo-analytics-job-1',
    'demo-enterprise',
    'demo-center-1',
    'demo-bay-1',
    'demo-analytics-vehicle-1',
    'demo-user-tech',
    'Completed',
    250.00,
    NOW() - INTERVAL '90 minutes',
    NOW() - INTERVAL '30 minutes',
    NOW() - INTERVAL '2 hours'
  ),
  (
    'demo-analytics-job-2',
    'demo-enterprise',
    'demo-center-1',
    'demo-bay-2',
    'demo-analytics-vehicle-2',
    'demo-user-tech',
    'Completed',
    350.00,
    NOW() - INTERVAL '3 hours',
    NOW() - INTERVAL '2 hours',
    NOW() - INTERVAL '4 hours'
  )
ON CONFLICT (job_id) DO NOTHING;
