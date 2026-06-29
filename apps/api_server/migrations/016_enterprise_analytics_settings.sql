-- Enterprise analytics RBAC toggles (owner-controlled supervisor access).

ALTER TABLE enterprises
  ADD COLUMN IF NOT EXISTS supervisor_analytics_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS supervisor_financial_access_enabled BOOLEAN NOT NULL DEFAULT FALSE;
