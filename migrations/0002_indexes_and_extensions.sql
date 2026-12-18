-- Migration 0002: Indexes and Task B/C schema extensions
-- Safe, additive-only migration (no destructive DROP/DELETE)

-- Required indexes
CREATE UNIQUE INDEX IF NOT EXISTS idx_users_phone ON users(phone);
CREATE INDEX IF NOT EXISTS idx_evidence_type_created ON evidence_reports(evidence_type, created_at);
CREATE INDEX IF NOT EXISTS idx_evidence_linked_incident ON evidence_reports(linked_incident);

-- Extensions to existing tables
ALTER TABLE users ADD COLUMN is_active INTEGER NOT NULL DEFAULT 1;

ALTER TABLE incidents ADD COLUMN assigned_to INTEGER;
ALTER TABLE incidents ADD COLUMN assigned_team TEXT;

ALTER TABLE evidence_reports ADD COLUMN client_id TEXT;
ALTER TABLE evidence_reports ADD COLUMN relayed_by INTEGER;
ALTER TABLE evidence_reports ADD COLUMN captured_at TEXT;
ALTER TABLE evidence_reports ADD COLUMN victim_count INTEGER;

CREATE UNIQUE INDEX IF NOT EXISTS idx_evidence_client_id ON evidence_reports(client_id) WHERE client_id IS NOT NULL;

ALTER TABLE local_knowledge ADD COLUMN media_url TEXT;
ALTER TABLE local_knowledge ADD COLUMN history TEXT DEFAULT '[]';

-- Live boat/vehicle tracking table
CREATE TABLE IF NOT EXISTS vehicles (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id INTEGER NOT NULL UNIQUE,
  label TEXT,
  vehicle_type TEXT DEFAULT 'Boat',
  location_lat REAL NOT NULL,
  location_lng REAL NOT NULL,
  active INTEGER NOT NULL DEFAULT 1,
  updated_at TEXT DEFAULT (datetime('now')),
  FOREIGN KEY (user_id) REFERENCES users(id)
);
