import { hashPassword } from './auth.js';
import { lookupNearestVillage } from './caderf.js';

export async function ensureSchema(db) {
  const statements = [
    `CREATE TABLE IF NOT EXISTS users (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, phone TEXT NOT NULL UNIQUE, password TEXT NOT NULL, role TEXT NOT NULL, location_lat REAL, location_lng REAL, is_active INTEGER NOT NULL DEFAULT 1, created_at TEXT DEFAULT (datetime('now')), updated_at TEXT DEFAULT (datetime('now')))`,
    `CREATE TABLE IF NOT EXISTS incidents (id INTEGER PRIMARY KEY AUTOINCREMENT, location_lat REAL, location_lng REAL, village TEXT, estimated_victims INTEGER, confidence_score REAL DEFAULT 0, needs TEXT DEFAULT '[]', status TEXT DEFAULT 'Open', priority TEXT DEFAULT 'Medium', timeline TEXT DEFAULT '[]', related_reports TEXT DEFAULT '[]', assigned_to INTEGER, assigned_team TEXT, created_at TEXT DEFAULT (datetime('now')), updated_at TEXT DEFAULT (datetime('now')))`,
    `CREATE TABLE IF NOT EXISTS evidence_reports (id INTEGER PRIMARY KEY AUTOINCREMENT, source TEXT NOT NULL, submitted_by INTEGER, location_lat REAL, location_lng REAL, timestamp TEXT DEFAULT (datetime('now')), evidence_type TEXT NOT NULL, description TEXT, media_url TEXT, status TEXT DEFAULT 'Pending', linked_incident INTEGER, client_id TEXT, relayed_by INTEGER, captured_at TEXT, victim_count INTEGER, created_at TEXT DEFAULT (datetime('now')), updated_at TEXT DEFAULT (datetime('now')))`,
    `CREATE TABLE IF NOT EXISTS local_knowledge (id INTEGER PRIMARY KEY AUTOINCREMENT, category TEXT NOT NULL, location_lat REAL, location_lng REAL, village TEXT, description TEXT NOT NULL, submitted_by INTEGER, media_url TEXT, history TEXT DEFAULT '[]', last_updated TEXT DEFAULT (datetime('now')), created_at TEXT DEFAULT (datetime('now')), updated_at TEXT DEFAULT (datetime('now')))`,
    `CREATE TABLE IF NOT EXISTS resource_inventory (id INTEGER PRIMARY KEY AUTOINCREMENT, owner_type TEXT NOT NULL, owner_id INTEGER, resource_type TEXT NOT NULL, quantity INTEGER DEFAULT 0, unit TEXT, created_at TEXT DEFAULT (datetime('now')), updated_at TEXT DEFAULT (datetime('now')))`,
    `CREATE TABLE IF NOT EXISTS vehicles (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id INTEGER NOT NULL UNIQUE, label TEXT, vehicle_type TEXT DEFAULT 'Boat', location_lat REAL NOT NULL, location_lng REAL NOT NULL, active INTEGER NOT NULL DEFAULT 1, updated_at TEXT DEFAULT (datetime('now')))`,
    `CREATE UNIQUE INDEX IF NOT EXISTS idx_users_phone ON users(phone)`,
    `CREATE INDEX IF NOT EXISTS idx_evidence_type_created ON evidence_reports(evidence_type, created_at)`,
    `CREATE INDEX IF NOT EXISTS idx_evidence_linked_incident ON evidence_reports(linked_incident)`,
    `CREATE UNIQUE INDEX IF NOT EXISTS idx_evidence_client_id ON evidence_reports(client_id) WHERE client_id IS NOT NULL`,
  ];

  for (const sql of statements) {
    await db.prepare(sql).run();
  }
}

export async function seedDatabase(db) {
  await ensureSchema(db);

  const countRow = await db.prepare('SELECT COUNT(*) as c FROM users').first();
  if (countRow && countRow.c > 0) {
    const lpuAdded = await ensureLpuDemoFacilities(db);
    return { seeded: false, message: lpuAdded ? 'LPU facilities & village backfill applied' : 'Database already seeded', users: countRow.c };
  }

  const pw = await hashPassword('password123');
  const seedUsers = [
    ['Bibek Gorai', '9000000001', pw, 'Citizen', 22.9868, 87.8550],
    ['Ravi Volunteer', '9000000002', pw, 'Volunteer', 22.9870, 87.8560],
    ['Balarampur Hospital', '9000000003', pw, 'Hospital', 22.9880, 87.8570],
    ['NDRF Team 1', '9000000004', pw, 'RescueTeam', 22.9860, 87.8540],
    ['Relief NGO', '9000000005', pw, 'NGO', 22.9875, 87.8565],
    ['Balarampur Relief Camp', '9000000006', pw, 'Camp', 22.9855, 87.8535],
    ['District Admin', '9000000007', pw, 'Admin', 22.9868, 87.8550],
    ['Asha Citizen (Relay)', '9000000008', pw, 'Citizen', 22.9872, 87.8552],
    ['Raina Volunteer 2', '9000000010', pw, 'Volunteer', 23.0667, 87.8833],
    ['Raina Primary Health', '9000000011', pw, 'Hospital', 23.0680, 87.8840],
    ['Seharabazar Flood Camp', '9000000012', pw, 'Camp', 23.0890, 87.8610],
  ];

  const insertUser = db.prepare(
    'INSERT INTO users (name, phone, password, role, location_lat, location_lng) VALUES (?, ?, ?, ?, ?, ?)'
  );
  for (const u of seedUsers) {
    await insertUser.bind(...u).run();
  }

  const citizen = await db.prepare('SELECT id FROM users WHERE phone = ?').bind('9000000001').first();
  const volunteer = await db.prepare('SELECT id FROM users WHERE phone = ?').bind('9000000002').first();
  const hospital = await db.prepare('SELECT id FROM users WHERE phone = ?').bind('9000000003').first();
  const ngo = await db.prepare('SELECT id FROM users WHERE phone = ?').bind('9000000005').first();
  const camp = await db.prepare('SELECT id FROM users WHERE phone = ?').bind('9000000006').first();
  const rainaHospital = await db.prepare('SELECT id FROM users WHERE phone = ?').bind('9000000011').first();
  const seharaCamp = await db.prepare('SELECT id FROM users WHERE phone = ?').bind('9000000012').first();

  // Sample incidents
  await db
    .prepare(
      'INSERT INTO incidents (location_lat, location_lng, village, estimated_victims, confidence_score, needs, status, priority, timeline, related_reports) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)'
    )
    .bind(
      22.9868,
      87.8550,
      'Balarampur',
      20,
      0.85,
      JSON.stringify(['Rescue', 'Food']),
      'Open',
      'High',
      JSON.stringify([
        { timestamp: new Date().toISOString(), actor: 'Citizen', action: 'Reported 20 people stuck on rooftop' },
        { timestamp: new Date().toISOString(), actor: 'Volunteer', action: 'Confirmed victims present near school' },
      ]),
      JSON.stringify([1, 2])
    )
    .run();

  await db
    .prepare(
      'INSERT INTO incidents (location_lat, location_lng, village, estimated_victims, confidence_score, needs, status, priority, timeline, related_reports) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)'
    )
    .bind(
      23.0667,
      87.8833,
      'Raina',
      12,
      0.64,
      JSON.stringify(['Water', 'Medicine']),
      'InProgress',
      'Medium',
      JSON.stringify([
        { timestamp: new Date().toISOString(), actor: 'Volunteer', action: '12 villagers need clean drinking water' },
      ]),
      JSON.stringify([3])
    )
    .run();

  // Sample evidence reports
  await db
    .prepare(
      'INSERT INTO evidence_reports (source, submitted_by, location_lat, location_lng, evidence_type, description, status, linked_incident, victim_count) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)'
    )
    .bind('Citizen', citizen.id, 22.9868, 87.8550, 'Rescue', '20 people stuck on rooftop near river', 'Reconciled', 1, 20)
    .run();

  await db
    .prepare(
      'INSERT INTO evidence_reports (source, submitted_by, location_lat, location_lng, evidence_type, description, status, linked_incident, victim_count) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)'
    )
    .bind('Volunteer', volunteer.id, 22.9870, 87.8560, 'Rescue', 'Confirmed 20 victims at Balarampur', 'Reconciled', 1, 20)
    .run();

  await db
    .prepare(
      'INSERT INTO evidence_reports (source, submitted_by, location_lat, location_lng, evidence_type, description, status, linked_incident, victim_count) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)'
    )
    .bind('Volunteer', volunteer.id, 23.0667, 87.8833, 'Water', '12 villagers need clean drinking water', 'Reconciled', 2, 12)
    .run();

  // Local knowledge
  const knowledgeEntries = [
    ['Bridge', 'Balarampur', 'Old bridge near river is weak, avoid heavy vehicles', volunteer.id, 22.9865, 87.8545],
    ['Shelter', 'Balarampur', 'Balarampur High School building is dry and used as shelter', volunteer.id, 22.9872, 87.8555],
    ['BoatLaunchPoint', 'Raina', 'Damodar north embankment ghat has shallow slope for motor boats', volunteer.id, 23.0672, 87.8825],
    ['DangerZone', 'Seharabazar', 'Submerged transformer pole near main market crossing', volunteer.id, 23.0895, 87.8615],
  ];
  for (const k of knowledgeEntries) {
    await db
      .prepare(
        'INSERT INTO local_knowledge (category, village, description, submitted_by, location_lat, location_lng) VALUES (?, ?, ?, ?, ?, ?)'
      )
      .bind(...k)
      .run();
  }

  // Resources
  const resources = [
    ['Hospital', hospital.id, 'Beds', 15, 'beds'],
    ['Hospital', hospital.id, 'Doctors', 4, 'doctors'],
    ['Hospital', hospital.id, 'Blood', 12, 'units'],
    ['Hospital', hospital.id, 'Medicine', 40, 'kits'],
    ['Hospital', hospital.id, 'Oxygen', 30, 'cylinders'],
    ['Hospital', rainaHospital.id, 'Beds', 8, 'beds'],
    ['Hospital', rainaHospital.id, 'Oxygen', 10, 'cylinders'],
    ['NGO', ngo.id, 'Food', 200, 'packets'],
    ['NGO', ngo.id, 'Water', 350, 'liters'],
    ['NGO', ngo.id, 'Blankets', 80, 'units'],
    ['NGO', ngo.id, 'Generators', 3, 'units'],
    ['Camp', camp.id, 'Capacity', 120, 'people'],
    ['Camp', camp.id, 'Occupied', 75, 'people'],
    ['Camp', camp.id, 'Food', 100, 'packets'],
    ['Camp', camp.id, 'Water', 200, 'liters'],
    ['Camp', seharaCamp.id, 'Capacity', 80, 'people'],
    ['Camp', seharaCamp.id, 'Occupied', 45, 'people'],
  ];
  for (const r of resources) {
    await db
      .prepare('INSERT INTO resource_inventory (owner_type, owner_id, resource_type, quantity, unit) VALUES (?, ?, ?, ?, ?)')
      .bind(...r)
      .run();
  }

  await ensureLpuDemoFacilities(db);

  return { seeded: true, message: 'Setup complete! Tables created and seed data inserted.', users: seedUsers.length };
}

export async function ensureLpuDemoFacilities(db) {
  let added = false;
  const existingLpu = await db.prepare('SELECT id FROM users WHERE phone = ?').bind('9000000020').first();
  if (!existingLpu) {
    const pw = await hashPassword('password123');
    const lpuUsers = [
      ['LPU Uni Hospital', '9000000020', pw, 'Hospital', 31.2536, 75.7037],
      ['LPU Hostel-1 Relief Camp', '9000000021', pw, 'Camp', 31.2508, 75.6995],
      ['Phagwara Seva NGO', '9000000022', pw, 'NGO', 31.2485, 75.7025],
      ['LPU Rescue Unit', '9000000023', pw, 'RescueTeam', 31.2515, 75.7005],
    ];
    for (const u of lpuUsers) {
      await db
        .prepare('INSERT OR IGNORE INTO users (name, phone, password, role, location_lat, location_lng) VALUES (?, ?, ?, ?, ?, ?)')
        .bind(...u)
        .run();
    }
    const lpuHosp = await db.prepare('SELECT id FROM users WHERE phone = ?').bind('9000000020').first();
    const lpuCamp = await db.prepare('SELECT id FROM users WHERE phone = ?').bind('9000000021').first();
    const lpuNgo = await db.prepare('SELECT id FROM users WHERE phone = ?').bind('9000000022').first();
    const lpuRes = [
      ...(lpuHosp ? [
        ['Hospital', lpuHosp.id, 'Beds', 25, 'beds'],
        ['Hospital', lpuHosp.id, 'Doctors', 6, 'doctors'],
        ['Hospital', lpuHosp.id, 'Blood', 15, 'units'],
        ['Hospital', lpuHosp.id, 'Medicine', 50, 'kits'],
        ['Hospital', lpuHosp.id, 'Oxygen', 40, 'cylinders'],
        ['Hospital', lpuHosp.id, 'IncomingPatients', 0, 'patients'],
      ] : []),
      ...(lpuCamp ? [
        ['Camp', lpuCamp.id, 'Capacity', 200, 'people'],
        ['Camp', lpuCamp.id, 'Occupied', 45, 'people'],
        ['Camp', lpuCamp.id, 'Food', 150, 'packets'],
        ['Camp', lpuCamp.id, 'Water', 300, 'liters'],
        ['Camp', lpuCamp.id, 'Medicine', 30, 'kits'],
      ] : []),
      ...(lpuNgo ? [
        ['NGO', lpuNgo.id, 'Food', 250, 'packets'],
        ['NGO', lpuNgo.id, 'Water', 400, 'liters'],
        ['NGO', lpuNgo.id, 'Blankets', 100, 'units'],
        ['NGO', lpuNgo.id, 'Generators', 4, 'units'],
      ] : []),
    ];
    for (const r of lpuRes) {
      await db
        .prepare('INSERT INTO resource_inventory (owner_type, owner_id, resource_type, quantity, unit) VALUES (?, ?, ?, ?, ?)')
        .bind(...r)
        .run();
    }
    const vol = await db.prepare('SELECT id FROM users WHERE role = ? LIMIT 1').bind('Volunteer').first();
    if (vol) {
      const lpuKnow = [
        ['Shelter', 'LPU Campus, Phagwara', 'Hostel-1 & Uni Auditorium safe elevated shelter for 200+ students', vol.id, 31.2508, 75.6995],
        ['DangerZone', 'Law Gate, Phagwara', 'Waterlogging near Law Gate underpass during heavy rain', vol.id, 31.2545, 75.6930],
      ];
      for (const k of lpuKnow) {
        await db
          .prepare('INSERT INTO local_knowledge (category, village, description, submitted_by, location_lat, location_lng) VALUES (?, ?, ?, ?, ?, ?)')
          .bind(...k)
          .run();
      }
    }
    added = true;
  }

  // Backfill any "Unknown location" incidents that match known regions (e.g. LPU Campus)
  const { results: unknowns } = await db
    .prepare("SELECT id, location_lat, location_lng FROM incidents WHERE village IS NULL OR village = 'Unknown location'")
    .all();
  for (const row of unknowns || []) {
    const resolved = await lookupNearestVillage(db, row.location_lat, row.location_lng);
    if (resolved && resolved !== 'Unknown location') {
      await db.prepare('UPDATE incidents SET village = ? WHERE id = ?').bind(resolved, row.id).run();
      added = true;
    }
  }
  return added;
}
