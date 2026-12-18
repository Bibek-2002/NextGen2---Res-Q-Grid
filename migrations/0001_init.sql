-- Migration 0001: Initial ResQGrid D1 Schema
-- Matches the baseline D1 tables created in resqgrid-db

CREATE TABLE IF NOT EXISTS users (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  phone TEXT NOT NULL UNIQUE,
  password TEXT NOT NULL,
  role TEXT NOT NULL CHECK(role IN ('Citizen','Volunteer','Hospital','NGO','Camp','RescueTeam','Admin')),
  location_lat REAL,
  location_lng REAL,
  created_at TEXT DEFAULT (datetime('now')),
  updated_at TEXT DEFAULT (datetime('now'))
);

CREATE TABLE IF NOT EXISTS incidents (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  location_lat REAL,
  location_lng REAL,
  village TEXT,
  estimated_victims INTEGER,
  confidence_score REAL DEFAULT 0,
  needs TEXT DEFAULT '[]',
  status TEXT DEFAULT 'Open' CHECK(status IN ('Open','InProgress','Resolved')),
  priority TEXT DEFAULT 'Medium' CHECK(priority IN ('Low','Medium','High')),
  timeline TEXT DEFAULT '[]',
  related_reports TEXT DEFAULT '[]',
  created_at TEXT DEFAULT (datetime('now')),
  updated_at TEXT DEFAULT (datetime('now'))
);

CREATE TABLE IF NOT EXISTS evidence_reports (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  source TEXT NOT NULL CHECK(source IN ('Citizen','Volunteer','Hospital','NGO','Camp','Drone')),
  submitted_by INTEGER,
  location_lat REAL,
  location_lng REAL,
  timestamp TEXT DEFAULT (datetime('now')),
  evidence_type TEXT NOT NULL CHECK(evidence_type IN ('Rescue','Food','Water','Medicine','Medical')),
  description TEXT,
  media_url TEXT,
  status TEXT DEFAULT 'Pending' CHECK(status IN ('Pending','Reconciled','Duplicate','Conflicting')),
  linked_incident INTEGER,
  created_at TEXT DEFAULT (datetime('now')),
  updated_at TEXT DEFAULT (datetime('now')),
  FOREIGN KEY (submitted_by) REFERENCES users(id),
  FOREIGN KEY (linked_incident) REFERENCES incidents(id)
);

CREATE TABLE IF NOT EXISTS local_knowledge (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  category TEXT NOT NULL CHECK(category IN ('Road','Bridge','Shelter','BoatLaunchPoint','WaterDepth','VillageContact','LocalLanguage','MedicalResource','LivestockArea','DangerZone')),
  location_lat REAL,
  location_lng REAL,
  village TEXT,
  description TEXT NOT NULL,
  submitted_by INTEGER,
  last_updated TEXT DEFAULT (datetime('now')),
  created_at TEXT DEFAULT (datetime('now')),
  updated_at TEXT DEFAULT (datetime('now')),
  FOREIGN KEY (submitted_by) REFERENCES users(id)
);

CREATE TABLE IF NOT EXISTS resource_inventory (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  owner_type TEXT NOT NULL CHECK(owner_type IN ('Hospital','NGO','Camp')),
  owner_id INTEGER,
  resource_type TEXT NOT NULL,
  quantity INTEGER DEFAULT 0,
  unit TEXT,
  created_at TEXT DEFAULT (datetime('now')),
  updated_at TEXT DEFAULT (datetime('now')),
  FOREIGN KEY (owner_id) REFERENCES users(id)
);
