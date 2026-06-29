CREATE TABLE center_service_prices (
  enterprise_id   TEXT NOT NULL REFERENCES enterprises(enterprise_id) ON DELETE CASCADE,
  center_id       TEXT NOT NULL REFERENCES centers(center_id) ON DELETE CASCADE,
  vehicle_type    TEXT NOT NULL,
  job_type        TEXT NOT NULL,
  price           NUMERIC(10, 2) NOT NULL DEFAULT 0,
  PRIMARY KEY (enterprise_id, center_id, vehicle_type, job_type)
);

CREATE INDEX idx_center_service_prices_center
  ON center_service_prices(center_id);
