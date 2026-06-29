-- Supports patron lookup by vehicle registration (enterprise + normalized plate).
CREATE INDEX IF NOT EXISTS idx_vehicles_plate_patron_lookup
  ON vehicles (enterprise_id, registration_number)
  INCLUDE (patron_id, owner_phone, owner_name);
