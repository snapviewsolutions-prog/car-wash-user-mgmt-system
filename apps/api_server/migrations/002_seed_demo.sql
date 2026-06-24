-- Demo enterprise, center, bays, and users (password: Demo123!)
INSERT INTO enterprises (enterprise_id, name)
VALUES ('demo-enterprise', 'Demo Car Wash');

INSERT INTO centers (center_id, enterprise_id, name)
VALUES ('demo-center-1', 'demo-enterprise', 'Main Center');

INSERT INTO bays (bay_id, center_id, enterprise_id, label)
VALUES
  ('demo-bay-1', 'demo-center-1', 'demo-enterprise', 'Bay 1'),
  ('demo-bay-2', 'demo-center-1', 'demo-enterprise', 'Bay 2');

INSERT INTO users (user_id, enterprise_id, email, display_name, password_hash, role, center_id)
VALUES
  (
    'demo-user-owner',
    'demo-enterprise',
    'owner@demo.local',
    'Demo Owner',
    '$2b$10$fcUY7hG8TDVAwXIzMlD1puZ8J8nfrxx.eir885ORvAiQM9zjiNKPW',
    'OWNER',
    NULL
  ),
  (
    'demo-user-supervisor',
    'demo-enterprise',
    'supervisor@demo.local',
    'Demo Supervisor',
    '$2b$10$fcUY7hG8TDVAwXIzMlD1puZ8J8nfrxx.eir885ORvAiQM9zjiNKPW',
    'SUPERVISOR',
    'demo-center-1'
  ),
  (
    'demo-user-tech',
    'demo-enterprise',
    'tech@demo.local',
    'Demo Technician',
    '$2b$10$fcUY7hG8TDVAwXIzMlD1puZ8J8nfrxx.eir885ORvAiQM9zjiNKPW',
    'TECHNICIAN',
    'demo-center-1'
  );
