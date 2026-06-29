-- Enterprise licensing, discovery registry fields, and demo install code.
ALTER TABLE enterprises
  ADD COLUMN IF NOT EXISTS aws_account_id TEXT,
  ADD COLUMN IF NOT EXISTS api_base_url TEXT,
  ADD COLUMN IF NOT EXISTS logo_url TEXT,
  ADD COLUMN IF NOT EXISTS theme_preset TEXT NOT NULL DEFAULT 'golden_premium',
  ADD COLUMN IF NOT EXISTS subscription_plan TEXT NOT NULL DEFAULT 'trial'
    CHECK (subscription_plan IN ('trial', 'annual')),
  ADD COLUMN IF NOT EXISTS subscription_expires_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS subscription_status TEXT NOT NULL DEFAULT 'active'
    CHECK (subscription_status IN ('active', 'grace', 'expired', 'suspended')),
  ADD COLUMN IF NOT EXISTS install_code_hash TEXT,
  ADD COLUMN IF NOT EXISTS activated_at TIMESTAMPTZ;

-- Demo enterprise: install code DEMO-INSTALL (bcrypt), trial active 1 year.
UPDATE enterprises
SET
  api_base_url = 'http://10.0.2.2:8080',
  theme_preset = 'golden_premium',
  subscription_plan = 'trial',
  subscription_expires_at = NOW() + INTERVAL '365 days',
  subscription_status = 'active',
  install_code_hash = '$2a$10$Kw3w.8a7W35aIetZXKeMY.SQi.xFX0YFAUfdhF.DSFzEeIksB3zq.',
  activated_at = NULL
WHERE enterprise_id = 'demo-enterprise';
