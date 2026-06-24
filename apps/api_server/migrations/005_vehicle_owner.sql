-- Owner contact fields on vehicles for plate-based lookup / quick-fill.
ALTER TABLE vehicles
  ADD COLUMN IF NOT EXISTS owner_name TEXT,
  ADD COLUMN IF NOT EXISTS owner_phone TEXT;

-- Demo vehicle for lookup verification (plate: KA01AB1234 or KA-01-AB-1234).
INSERT INTO vehicles (
  vehicle_id,
  enterprise_id,
  center_id,
  registration_number,
  make,
  model,
  color,
  owner_name,
  owner_phone
)
VALUES (
  'demo-lookup-vehicle',
  'demo-enterprise',
  'demo-center-1',
  'KA01AB1234',
  'Honda',
  'City',
  'White',
  'Rajesh Kumar',
  '9876543210'
)
ON CONFLICT (enterprise_id, registration_number) DO UPDATE
SET make = EXCLUDED.make,
    model = EXCLUDED.model,
    color = EXCLUDED.color,
    owner_name = EXCLUDED.owner_name,
    owner_phone = EXCLUDED.owner_phone;
