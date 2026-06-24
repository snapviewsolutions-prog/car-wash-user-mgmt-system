-- Second enterprise for tenancy isolation tests (password: Demo123!)
INSERT INTO enterprises (enterprise_id, name)
VALUES ('other-enterprise', 'Other Car Wash');

INSERT INTO users (user_id, enterprise_id, email, display_name, password_hash, role, center_id)
VALUES (
  'other-user-owner',
  'other-enterprise',
  'owner@other.local',
  'Other Owner',
  '$2b$10$fcUY7hG8TDVAwXIzMlD1puZ8J8nfrxx.eir885ORvAiQM9zjiNKPW',
  'OWNER',
  NULL
);
