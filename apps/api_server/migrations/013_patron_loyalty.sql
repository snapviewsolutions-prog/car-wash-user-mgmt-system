-- Patron loyalty (RFM) schema: phone-based accounts, tier overrides, audit history.

CREATE TABLE patrons (
  patron_id              TEXT PRIMARY KEY,
  enterprise_id          TEXT NOT NULL REFERENCES enterprises(enterprise_id),
  primary_phone          TEXT NOT NULL,
  display_name           TEXT,
  frequency_score        SMALLINT,
  monetary_score         SMALLINT,
  weighted_score         NUMERIC(4, 2),
  tier                   TEXT NOT NULL DEFAULT 'Bronze'
                         CHECK (tier IN ('Bronze', 'Silver', 'Gold', 'Platinum', 'Diamond')),
  visits_last_365d       INT NOT NULL DEFAULT 0,
  spend_inr_last_365d    NUMERIC(14, 2) NOT NULL DEFAULT 0,
  tier_calculated_at     TIMESTAMPTZ,
  created_at             TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at             TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (enterprise_id, primary_phone)
);

CREATE INDEX idx_patrons_enterprise_tier ON patrons(enterprise_id, tier);
CREATE INDEX idx_patrons_enterprise_phone ON patrons(enterprise_id, primary_phone);

CREATE TABLE patron_secondary_phones (
  patron_id       TEXT NOT NULL REFERENCES patrons(patron_id) ON DELETE CASCADE,
  enterprise_id   TEXT NOT NULL REFERENCES enterprises(enterprise_id),
  secondary_phone TEXT NOT NULL,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (enterprise_id, secondary_phone),
  UNIQUE (patron_id, secondary_phone)
);

CREATE TABLE patron_tier_overrides (
  override_id     TEXT PRIMARY KEY,
  patron_id       TEXT NOT NULL REFERENCES patrons(patron_id) ON DELETE CASCADE,
  enterprise_id   TEXT NOT NULL REFERENCES enterprises(enterprise_id),
  source_job_id   TEXT NOT NULL REFERENCES jobs(job_id),
  floor_tier      TEXT NOT NULL CHECK (floor_tier IN ('Gold', 'Platinum', 'Diamond')),
  expires_at      TIMESTAMPTZ NOT NULL,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_patron_overrides_patron_expires
  ON patron_tier_overrides(patron_id, expires_at DESC);

CREATE TABLE patron_tier_history (
  history_id          TEXT PRIMARY KEY,
  patron_id           TEXT NOT NULL REFERENCES patrons(patron_id) ON DELETE CASCADE,
  enterprise_id       TEXT NOT NULL REFERENCES enterprises(enterprise_id),
  tier                TEXT NOT NULL,
  weighted_score      NUMERIC(4, 2),
  visits_last_365d    INT,
  spend_inr_last_365d NUMERIC(14, 2),
  override_applied    BOOLEAN NOT NULL DEFAULT FALSE,
  computed_at         TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_patron_tier_history_patron
  ON patron_tier_history(patron_id, computed_at DESC);

ALTER TABLE vehicles
  ADD COLUMN IF NOT EXISTS patron_id TEXT REFERENCES patrons(patron_id);

CREATE INDEX IF NOT EXISTS idx_vehicles_patron
  ON vehicles(enterprise_id, patron_id);

ALTER TABLE jobs
  ADD COLUMN IF NOT EXISTS patron_id TEXT REFERENCES patrons(patron_id),
  ADD COLUMN IF NOT EXISTS refunded_amount NUMERIC(12, 2) NOT NULL DEFAULT 0;

CREATE INDEX IF NOT EXISTS idx_jobs_patron_completed
  ON jobs(enterprise_id, patron_id, completed_at)
  WHERE status = 'Completed';

-- Scoring helpers (immutable)
CREATE OR REPLACE FUNCTION loyalty_score_frequency(visits INT) RETURNS SMALLINT AS $$
  SELECT CASE
    WHEN visits >= 24 THEN 5
    WHEN visits >= 12 THEN 4
    WHEN visits >= 6  THEN 3
    WHEN visits >= 3  THEN 2
    WHEN visits >= 1  THEN 1
    ELSE 0
  END;
$$ LANGUAGE SQL IMMUTABLE;

CREATE OR REPLACE FUNCTION loyalty_score_monetary(spend NUMERIC) RETURNS SMALLINT AS $$
  SELECT CASE
    WHEN spend >= 15000 THEN 5
    WHEN spend >= 7000  THEN 4
    WHEN spend >= 3500  THEN 3
    WHEN spend >= 1200  THEN 2
    WHEN spend > 0      THEN 1
    ELSE 0
  END;
$$ LANGUAGE SQL IMMUTABLE;

CREATE OR REPLACE FUNCTION loyalty_score_to_tier(w NUMERIC) RETURNS TEXT AS $$
  SELECT CASE
    WHEN w >= 4.5 THEN 'Diamond'
    WHEN w >= 3.6 THEN 'Platinum'
    WHEN w >= 2.6 THEN 'Gold'
    WHEN w >= 1.6 THEN 'Silver'
    ELSE 'Bronze'
  END;
$$ LANGUAGE SQL IMMUTABLE;

CREATE OR REPLACE FUNCTION loyalty_tier_rank(t TEXT) RETURNS INT AS $$
  SELECT CASE t
    WHEN 'Bronze' THEN 1
    WHEN 'Silver' THEN 2
    WHEN 'Gold' THEN 3
    WHEN 'Platinum' THEN 4
    WHEN 'Diamond' THEN 5
    ELSE 1
  END;
$$ LANGUAGE SQL IMMUTABLE;

CREATE OR REPLACE FUNCTION loyalty_effective_spend(amount_paid NUMERIC, refunded NUMERIC)
RETURNS NUMERIC AS $$
  SELECT GREATEST(COALESCE(amount_paid, 0) - COALESCE(refunded, 0), 0);
$$ LANGUAGE SQL IMMUTABLE;

-- Daily / on-demand loyalty refresh
CREATE OR REPLACE PROCEDURE refresh_patron_loyalty(p_enterprise_id TEXT DEFAULT NULL)
LANGUAGE plpgsql AS $$
DECLARE
  v_window_start TIMESTAMPTZ := NOW() - INTERVAL '365 days';
  rec RECORD;
BEGIN
  WITH metrics AS (
    SELECT
      p.patron_id,
      p.enterprise_id,
      p.tier AS old_tier,
      COUNT(j.job_id)::INT AS visits,
      COALESCE(
        SUM(loyalty_effective_spend(j.amount_paid, j.refunded_amount)),
        0
      ) AS spend
    FROM patrons p
    LEFT JOIN jobs j
      ON j.patron_id = p.patron_id
     AND j.status = 'Completed'
     AND j.completed_at >= v_window_start
     AND j.completed_at < NOW()
    WHERE p_enterprise_id IS NULL OR p.enterprise_id = p_enterprise_id
    GROUP BY p.patron_id, p.enterprise_id, p.tier
  ),
  scored AS (
    SELECT
      m.patron_id,
      m.enterprise_id,
      m.old_tier,
      m.visits,
      m.spend,
      loyalty_score_frequency(m.visits) AS f_score,
      loyalty_score_monetary(m.spend) AS m_score,
      ROUND(
        loyalty_score_frequency(m.visits) * 0.4
        + loyalty_score_monetary(m.spend) * 0.6,
        2
      ) AS weighted,
      loyalty_score_to_tier(
        loyalty_score_frequency(m.visits) * 0.4
        + loyalty_score_monetary(m.spend) * 0.6
      ) AS calc_tier
    FROM metrics m
  ),
  with_override AS (
    SELECT
      s.*,
      (
        SELECT o.floor_tier
        FROM patron_tier_overrides o
        WHERE o.patron_id = s.patron_id
          AND o.expires_at > NOW()
        ORDER BY loyalty_tier_rank(o.floor_tier) DESC, o.expires_at DESC
        LIMIT 1
      ) AS floor_tier
    FROM scored s
  ),
  final AS (
    SELECT
      patron_id,
      enterprise_id,
      old_tier,
      visits,
      spend,
      f_score,
      m_score,
      weighted,
      CASE
        WHEN floor_tier IS NOT NULL
         AND loyalty_tier_rank(floor_tier) > loyalty_tier_rank(calc_tier)
        THEN floor_tier
        ELSE calc_tier
      END AS final_tier,
      floor_tier IS NOT NULL
        AND loyalty_tier_rank(floor_tier) > loyalty_tier_rank(calc_tier) AS override_applied
    FROM with_override
  )
  UPDATE patrons p
  SET
    visits_last_365d      = f.visits,
    spend_inr_last_365d   = f.spend,
    frequency_score       = f.f_score,
    monetary_score        = f.m_score,
    weighted_score        = f.weighted,
    tier                  = f.final_tier,
    tier_calculated_at    = NOW(),
    updated_at            = NOW()
  FROM final f
  WHERE p.patron_id = f.patron_id;

  FOR rec IN
    SELECT f.patron_id, f.enterprise_id, f.old_tier, f.final_tier,
           f.weighted, f.visits, f.spend, f.override_applied
    FROM (
      SELECT
        p.patron_id,
        p.enterprise_id,
        p.tier AS final_tier,
        p.weighted_score AS weighted,
        p.visits_last_365d AS visits,
        p.spend_inr_last_365d AS spend,
        FALSE AS override_applied,
        (
          SELECT h.tier
          FROM patron_tier_history h
          WHERE h.patron_id = p.patron_id
          ORDER BY h.computed_at DESC
          LIMIT 1
        ) AS old_tier
      FROM patrons p
      WHERE p_enterprise_id IS NULL OR p.enterprise_id = p_enterprise_id
    ) f
    WHERE f.old_tier IS DISTINCT FROM f.final_tier
  LOOP
    INSERT INTO patron_tier_history (
      history_id, patron_id, enterprise_id, tier, weighted_score,
      visits_last_365d, spend_inr_last_365d, override_applied
    )
    VALUES (
      gen_random_uuid()::text,
      rec.patron_id,
      rec.enterprise_id,
      rec.final_tier,
      rec.weighted,
      rec.visits,
      rec.spend,
      rec.override_applied
    );
  END LOOP;
END;
$$;

-- Backfill patrons from existing vehicle owner phones
INSERT INTO patrons (patron_id, enterprise_id, primary_phone, display_name)
SELECT
  gen_random_uuid()::text,
  v.enterprise_id,
  right(regexp_replace(v.owner_phone, '[^0-9]', '', 'g'), 10),
  MAX(v.owner_name)
FROM vehicles v
WHERE v.owner_phone IS NOT NULL
  AND length(regexp_replace(v.owner_phone, '[^0-9]', '', 'g')) >= 10
GROUP BY
  v.enterprise_id,
  right(regexp_replace(v.owner_phone, '[^0-9]', '', 'g'), 10)
ON CONFLICT (enterprise_id, primary_phone) DO NOTHING;

UPDATE vehicles v
SET patron_id = p.patron_id
FROM patrons p
WHERE v.owner_phone IS NOT NULL
  AND v.enterprise_id = p.enterprise_id
  AND p.primary_phone = right(regexp_replace(v.owner_phone, '[^0-9]', '', 'g'), 10)
  AND v.patron_id IS NULL;

UPDATE jobs j
SET patron_id = v.patron_id
FROM vehicles v
WHERE j.vehicle_id = v.vehicle_id
  AND j.patron_id IS NULL
  AND v.patron_id IS NOT NULL;

CALL refresh_patron_loyalty(NULL);
