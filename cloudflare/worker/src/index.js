import { Hono } from 'hono';
import { cors } from 'hono/cors';
import {
  checkLoginRateLimit,
  hashPassword,
  signJWT,
  verifyJWT,
  verifyPassword,
} from './auth.js';
import { reconcileNewReport, safeParseArray } from './caderf.js';
import { RealtimeHub } from './hub.js';
import { seedDatabase } from './seed.js';

export { RealtimeHub };

const ROLES = ['Citizen', 'Volunteer', 'Hospital', 'NGO', 'Camp', 'RescueTeam', 'Admin'];
const EVIDENCE_TYPES = ['Rescue', 'Food', 'Water', 'Medicine', 'Medical'];
const KNOWLEDGE_CATEGORIES = [
  'Road',
  'Bridge',
  'Shelter',
  'BoatLaunchPoint',
  'WaterDepth',
  'VillageContact',
  'LocalLanguage',
  'MedicalResource',
  'LivestockArea',
  'DangerZone',
];
const INCIDENT_STATUSES = ['Open', 'InProgress', 'Resolved'];

function userToJSON(row) {
  if (!row) return null;
  return {
    _id: String(row.id),
    id: String(row.id),
    name: row.name,
    phone: row.phone,
    role: row.role,
    isActive: row.is_active !== 0,
    location:
      row.location_lat != null && row.location_lng != null
        ? { lat: row.location_lat, lng: row.location_lng }
        : null,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

function reportToJSON(row) {
  if (!row) return null;
  return {
    _id: String(row.id),
    source: row.source,
    submittedBy: row.submitted_by ? String(row.submitted_by) : null,
    location: { lat: row.location_lat, lng: row.location_lng },
    timestamp: row.timestamp,
    evidenceType: row.evidence_type,
    description: row.description,
    mediaURL: row.media_url,
    status: row.status,
    linkedIncident: row.linked_incident ? String(row.linked_incident) : null,
    clientId: row.client_id || null,
    relayedBy: row.relayed_by ? String(row.relayed_by) : null,
    capturedAt: row.captured_at || null,
    victimCount: row.victim_count ?? null,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

function incidentToJSON(row) {
  if (!row) return null;
  return {
    _id: String(row.id),
    location: { lat: row.location_lat, lng: row.location_lng },
    village: row.village,
    estimatedVictims: row.estimated_victims,
    confidenceScore: row.confidence_score,
    needs: safeParseArray(row.needs),
    status: row.status,
    priority: row.priority,
    timeline: safeParseArray(row.timeline),
    relatedReports: safeParseArray(row.related_reports).map(String),
    assignedTo: row.assigned_to ? String(row.assigned_to) : null,
    assignedTeam: row.assigned_team || null,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

function knowledgeToJSON(row) {
  if (!row) return null;
  return {
    _id: String(row.id),
    category: row.category,
    location:
      row.location_lat != null && row.location_lng != null
        ? { lat: row.location_lat, lng: row.location_lng }
        : null,
    village: row.village,
    description: row.description,
    mediaURL: row.media_url || null,
    submittedBy: row.submitted_by ? String(row.submitted_by) : null,
    history: safeParseArray(row.history),
    lastUpdated: row.last_updated,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

function resourceToJSON(row) {
  if (!row) return null;
  const res = {
    _id: String(row.id),
    ownerType: row.owner_type,
    ownerId: row.owner_id ? String(row.owner_id) : null,
    resourceType: row.resource_type,
    quantity: row.quantity,
    unit: row.unit,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
  if (row.owner_name) {
    res.ownerId = {
      _id: String(row.owner_id),
      name: row.owner_name,
      role: row.owner_role,
      location:
        row.owner_lat != null && row.owner_lng != null
          ? { lat: row.owner_lat, lng: row.owner_lng }
          : null,
    };
  }
  return res;
}

async function populateIncident(db, row) {
  if (!row) return null;
  const inc = incidentToJSON(row);
  const reportIds = safeParseArray(row.related_reports);
  if (reportIds.length > 0) {
    const placeholders = reportIds.map(() => '?').join(',');
    const { results: reports } = await db
      .prepare(`SELECT * FROM evidence_reports WHERE id IN (${placeholders})`)
      .bind(...reportIds)
      .all();
    inc.relatedReports = (reports || []).map(reportToJSON);
  }
  return inc;
}

async function broadcastEvent(env, event, data) {
  if (!env.REALTIME_HUB) return;
  try {
    const id = env.REALTIME_HUB.idFromName('global');
    const stub = env.REALTIME_HUB.get(id);
    await stub.fetch('https://hub/broadcast', {
      method: 'POST',
      body: JSON.stringify({ event, data, timestamp: new Date().toISOString() }),
    });
  } catch {
    // Non-fatal if hub is unavailable in tests
  }
}

export function createApp() {
  const app = new Hono();

  app.use('*', async (c, next) => {
    const rawOrigins = c.env.ALLOWED_ORIGINS || 'https://resqgrid-dashboard.pages.dev,http://localhost:5173';
    const allowed = rawOrigins.split(',').map((s) => s.trim()).filter(Boolean);
    return cors({
      origin: (origin) => {
        if (!origin) return allowed[0];
        if (allowed.includes(origin)) return origin;
        return '';
      },
      allowHeaders: ['Content-Type', 'Authorization'],
      allowMethods: ['GET', 'POST', 'PUT', 'PATCH', 'OPTIONS'],
    })(c, next);
  });

  async function requireAuth(c, allowedRoles = []) {
    const authHeader = c.req.header('Authorization') || '';
    if (!authHeader.startsWith('Bearer ')) {
      return { error: c.json({ message: 'No token provided' }, 401) };
    }
    const token = authHeader.slice(7).trim();
    const secret = c.env.JWT_SECRET;
    const payload = await verifyJWT(token, secret);
    if (!payload) {
      return { error: c.json({ message: 'Invalid or expired token' }, 401) };
    }
    const dbUser = await c.env.DB.prepare('SELECT id, name, role, is_active FROM users WHERE id = ?')
      .bind(payload.id)
      .first();
    if (!dbUser || dbUser.is_active === 0) {
      return { error: c.json({ message: 'User account disabled or not found' }, 401) };
    }
    if (allowedRoles.length > 0 && !allowedRoles.includes(dbUser.role)) {
      return { error: c.json({ message: 'Access denied for this role' }, 403) };
    }
    return { user: { id: dbUser.id, name: dbUser.name, role: dbUser.role } };
  }

  // Health & root
  app.get('/', (c) => c.json({ message: 'ResQGrid API is running on Cloudflare Workers', status: 'ok' }));
  app.get('/health', async (c) => {
    try {
      await c.env.DB.prepare('SELECT 1').first();
      return c.json({ server: 'ok', database: 'd1-connected' });
    } catch (err) {
      return c.json({ server: 'ok', database: 'disconnected', message: err.message }, 503);
    }
  });
  app.get('/api/health', async (c) => {
    try {
      await c.env.DB.prepare('SELECT 1').first();
      return c.json({ server: 'ok', database: 'd1-connected' });
    } catch (err) {
      return c.json({ server: 'ok', database: 'disconnected', message: err.message }, 503);
    }
  });

  // WebSocket upgrade
  app.get('/ws', async (c) => {
    if (!c.env.REALTIME_HUB) {
      return c.json({ message: 'Realtime hub not configured' }, 503);
    }
    const id = c.env.REALTIME_HUB.idFromName('global');
    const stub = c.env.REALTIME_HUB.get(id);
    return stub.fetch(c.req.raw);
  });

  // Setup (idempotent)
  app.post('/api/setup', async (c) => {
    try {
      const result = await seedDatabase(c.env.DB);
      return c.json(result);
    } catch (err) {
      return c.json({ message: err.message }, 500);
    }
  });

  // Auth
  app.post('/api/auth/register', async (c) => {
    const body = await c.req.json().catch(() => ({}));
    const { name, phone, password, role, location } = body;
    if (!name || !phone || !password || !role) {
      return c.json({ message: 'Missing required fields' }, 400);
    }
    if (!ROLES.includes(role)) {
      return c.json({ message: 'Invalid role' }, 400);
    }
    if (String(password).length < 6) {
      return c.json({ message: 'Password must be at least 6 characters' }, 400);
    }
    const existing = await c.env.DB.prepare('SELECT id FROM users WHERE phone = ?').bind(String(phone).trim()).first();
    if (existing) {
      return c.json({ message: 'Phone number already registered' }, 409);
    }
    const hashed = await hashPassword(String(password));
    const lat = location?.lat != null ? Number(location.lat) : null;
    const lng = location?.lng != null ? Number(location.lng) : null;
    const res = await c.env.DB.prepare(
      'INSERT INTO users (name, phone, password, role, location_lat, location_lng) VALUES (?, ?, ?, ?, ?, ?)'
    )
      .bind(String(name).trim(), String(phone).trim(), hashed, role, lat, lng)
      .run();

    return c.json({ message: 'User registered', userId: String(res.meta.last_row_id) }, 201);
  });

  app.post('/api/auth/login', async (c) => {
    const ip = c.req.header('cf-connecting-ip') || 'local';
    const body = await c.req.json().catch(() => ({}));
    const { phone, password } = body;
    if (!phone || !password) {
      return c.json({ message: 'Phone and password are required' }, 400);
    }
    if (!checkLoginRateLimit(`${ip}:${phone}`)) {
      return c.json({ message: 'Too many login attempts. Please wait a minute.' }, 429);
    }
    const user = await c.env.DB.prepare('SELECT * FROM users WHERE phone = ?').bind(String(phone).trim()).first();
    if (!user) {
      return c.json({ message: 'Invalid phone or password' }, 401);
    }
    if (user.is_active === 0) {
      return c.json({ message: 'Account is disabled' }, 403);
    }
    const match = await verifyPassword(String(password), user.password);
    if (!match) {
      return c.json({ message: 'Invalid phone or password' }, 401);
    }
    const token = await signJWT({ id: user.id, role: user.role }, c.env.JWT_SECRET);
    return c.json({
      token,
      user: { id: String(user.id), name: user.name, role: user.role },
    });
  });

  // SOS & My Reports
  app.post('/api/sos', async (c) => {
    const auth = await requireAuth(c);
    if (auth.error) return auth.error;
    const body = await c.req.json().catch(() => ({}));
    const { location, evidenceType, description, mediaURL, photo, victimCount, clientId, relayedBy, capturedAt } = body;

    if (!location || location.lat == null || location.lng == null || !evidenceType) {
      return c.json({ message: 'location and evidenceType are required' }, 400);
    }
    if (!EVIDENCE_TYPES.includes(evidenceType)) {
      return c.json({ message: 'Invalid evidenceType' }, 400);
    }

    // Idempotency check using clientId
    if (clientId) {
      const existingReport = await c.env.DB.prepare('SELECT * FROM evidence_reports WHERE client_id = ?')
        .bind(String(clientId))
        .first();
      if (existingReport) {
        const existingIncident = existingReport.linked_incident
          ? await c.env.DB.prepare('SELECT * FROM incidents WHERE id = ?').bind(existingReport.linked_incident).first()
          : null;
        return c.json(
          {
            message: 'SOS already submitted (idempotent)',
            duplicateClientId: true,
            report: reportToJSON(existingReport),
            incident: await populateIncident(c.env.DB, existingIncident),
          },
          200
        );
      }
    }

    const media = mediaURL || photo || null;
    const parsedVictimCount = victimCount != null && Number.isFinite(Number(victimCount)) ? Number(victimCount) : null;
    const source = ['Citizen', 'Volunteer', 'Hospital', 'NGO', 'Camp', 'Drone'].includes(auth.user.role)
      ? auth.user.role
      : 'Citizen';

    const insertRes = await c.env.DB.prepare(
      'INSERT INTO evidence_reports (source, submitted_by, location_lat, location_lng, evidence_type, description, media_url, status, client_id, relayed_by, captured_at, victim_count) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)'
    )
      .bind(
        source,
        auth.user.id,
        Number(location.lat),
        Number(location.lng),
        evidenceType,
        description ? String(description) : null,
        media ? String(media) : null,
        'Pending',
        clientId ? String(clientId) : null,
        relayedBy ? Number(relayedBy) : null,
        capturedAt ? String(capturedAt) : null,
        parsedVictimCount
      )
      .run();

    const reportId = insertRes.meta.last_row_id;
    const incidentRow = await reconcileNewReport(c.env.DB, reportId);
    const updatedReport = await c.env.DB.prepare('SELECT * FROM evidence_reports WHERE id = ?').bind(reportId).first();
    const populatedIncident = await populateIncident(c.env.DB, incidentRow);

    await broadcastEvent(c.env, 'incident-updated', populatedIncident);

    return c.json(
      {
        message: 'SOS submitted',
        report: reportToJSON(updatedReport),
        incident: populatedIncident,
      },
      201
    );
  });

  app.get('/api/sos/my-reports', async (c) => {
    const auth = await requireAuth(c);
    if (auth.error) return auth.error;
    const { results } = await c.env.DB.prepare(
      `SELECT er.*, i.status as incident_status, i.timeline as incident_timeline, i.village as incident_village, i.confidence_score as incident_confidence
       FROM evidence_reports er
       LEFT JOIN incidents i ON er.linked_incident = i.id
       WHERE er.submitted_by = ?
       ORDER BY er.created_at DESC`
    )
      .bind(auth.user.id)
      .all();

    const mapped = (results || []).map((row) => {
      const r = reportToJSON(row);
      if (row.linked_incident) {
        r.incidentStatus = row.incident_status || null;
        r.incidentVillage = row.incident_village || null;
        r.incidentConfidence = row.incident_confidence ?? null;
        r.incidentTimeline = safeParseArray(row.incident_timeline);
      }
      return r;
    });
    return c.json(mapped);
  });

  // Incidents (all responder/facility roles + Admin; blocked for Citizen)
  app.get('/api/incidents', async (c) => {
    const auth = await requireAuth(c, ['Volunteer', 'RescueTeam', 'Admin', 'Hospital', 'NGO', 'Camp']);
    if (auth.error) return auth.error;

    const status = c.req.query('status');
    const priority = c.req.query('priority');
    const need = c.req.query('need');
    const village = c.req.query('village');

    let query = 'SELECT * FROM incidents WHERE 1=1';
    const params = [];
    if (status) {
      query += ' AND status = ?';
      params.push(status);
    }
    if (priority) {
      query += ' AND priority = ?';
      params.push(priority);
    }
    if (village) {
      query += ' AND LOWER(village) LIKE ?';
      params.push(`%${village.toLowerCase()}%`);
    }
    query += " ORDER BY CASE priority WHEN 'High' THEN 1 WHEN 'Medium' THEN 2 ELSE 3 END, updated_at DESC";

    const { results } = params.length
      ? await c.env.DB.prepare(query).bind(...params).all()
      : await c.env.DB.prepare(query).all();

    const populated = [];
    for (const row of results || []) {
      const inc = await populateIncident(c.env.DB, row);
      if (need && !inc.needs.includes(need)) continue;
      populated.push(inc);
    }
    return c.json(populated);
  });

  app.get('/api/incidents/:id', async (c) => {
    const auth = await requireAuth(c, ['Volunteer', 'RescueTeam', 'Admin', 'Hospital', 'NGO', 'Camp']);
    if (auth.error) return auth.error;
    const id = c.req.param('id');
    const row = await c.env.DB.prepare('SELECT * FROM incidents WHERE id = ?').bind(id).first();
    if (!row) return c.json({ message: 'Incident not found' }, 404);
    return c.json(await populateIncident(c.env.DB, row));
  });

  app.patch('/api/incidents/:id/status', async (c) => {
    const auth = await requireAuth(c, ['Volunteer', 'RescueTeam', 'Admin']);
    if (auth.error) return auth.error;
    const id = c.req.param('id');
    const body = await c.req.json().catch(() => ({}));
    const { status, note } = body;

    if (!INCIDENT_STATUSES.includes(status)) {
      return c.json({ message: `status must be one of: ${INCIDENT_STATUSES.join(', ')}` }, 400);
    }
    const row = await c.env.DB.prepare('SELECT * FROM incidents WHERE id = ?').bind(id).first();
    if (!row) return c.json({ message: 'Incident not found' }, 404);

    const timeline = safeParseArray(row.timeline);
    const actionText = note
      ? `Status changed from ${row.status} to ${status}: ${note}`
      : `Status changed from ${row.status} to ${status}`;
    timeline.push({
      timestamp: new Date().toISOString(),
      actor: `${auth.user.role} (${auth.user.name})`,
      action: actionText,
    });

    await c.env.DB.prepare('UPDATE incidents SET status = ?, timeline = ?, updated_at = CURRENT_TIMESTAMP WHERE id = ?')
      .bind(status, JSON.stringify(timeline), id)
      .run();

    const updated = await c.env.DB.prepare('SELECT * FROM incidents WHERE id = ?').bind(id).first();
    const inc = await populateIncident(c.env.DB, updated);
    await broadcastEvent(c.env, 'incident-updated', inc);

    return c.json({ message: 'Incident status updated', incident: inc });
  });

  app.post('/api/incidents/:id/assign', async (c) => {
    const auth = await requireAuth(c, ['RescueTeam', 'Admin']);
    if (auth.error) return auth.error;
    const id = c.req.param('id');
    const body = await c.req.json().catch(() => ({}));
    const assignedTo = body.assignedTo ? Number(body.assignedTo) : auth.user.id;
    const assignedTeam = body.assignedTeam || auth.user.name;

    const row = await c.env.DB.prepare('SELECT * FROM incidents WHERE id = ?').bind(id).first();
    if (!row) return c.json({ message: 'Incident not found' }, 404);

    const timeline = safeParseArray(row.timeline);
    timeline.push({
      timestamp: new Date().toISOString(),
      actor: `${auth.user.role} (${auth.user.name})`,
      action: `Assigned to ${assignedTeam}`,
    });

    const nextStatus = row.status === 'Open' ? 'InProgress' : row.status;
    await c.env.DB.prepare(
      'UPDATE incidents SET assigned_to = ?, assigned_team = ?, status = ?, timeline = ?, updated_at = CURRENT_TIMESTAMP WHERE id = ?'
    )
      .bind(assignedTo, String(assignedTeam), nextStatus, JSON.stringify(timeline), id)
      .run();

    const updated = await c.env.DB.prepare('SELECT * FROM incidents WHERE id = ?').bind(id).first();
    const inc = await populateIncident(c.env.DB, updated);
    await broadcastEvent(c.env, 'incident-updated', inc);

    return c.json({ message: 'Incident assigned', incident: inc });
  });

  // Knowledge (never delete; PUT updates only and keeps history)
  app.post('/api/knowledge', async (c) => {
    const auth = await requireAuth(c);
    if (auth.error) return auth.error;
    const body = await c.req.json().catch(() => ({}));
    const { category, description, location, village, mediaURL } = body;
    if (!category || !description) {
      return c.json({ message: 'category and description are required' }, 400);
    }
    if (!KNOWLEDGE_CATEGORIES.includes(category)) {
      return c.json({ message: 'Invalid knowledge category' }, 400);
    }
    const villageKey = village ? String(village).trim() : null;
    const existing = villageKey
      ? await c.env.DB.prepare('SELECT * FROM local_knowledge WHERE category = ? AND village = ?')
          .bind(category, villageKey)
          .first()
      : await c.env.DB.prepare('SELECT * FROM local_knowledge WHERE category = ? AND village IS NULL')
          .bind(category)
          .first();

    if (existing) {
      const history = safeParseArray(existing.history);
      history.push({
        description: existing.description,
        updatedAt: existing.last_updated,
        submittedBy: existing.submitted_by,
      });
      const lat = location?.lat != null ? Number(location.lat) : existing.location_lat;
      const lng = location?.lng != null ? Number(location.lng) : existing.location_lng;
      await c.env.DB.prepare(
        'UPDATE local_knowledge SET description = ?, location_lat = ?, location_lng = ?, media_url = COALESCE(?, media_url), submitted_by = ?, history = ?, last_updated = CURRENT_TIMESTAMP, updated_at = CURRENT_TIMESTAMP WHERE id = ?'
      )
        .bind(String(description), lat, lng, mediaURL || null, auth.user.id, JSON.stringify(history), existing.id)
        .run();
      const entry = await c.env.DB.prepare('SELECT * FROM local_knowledge WHERE id = ?').bind(existing.id).first();
      return c.json({ message: 'Knowledge entry updated', entry: knowledgeToJSON(entry) }, 200);
    }

    const lat = location?.lat != null ? Number(location.lat) : null;
    const lng = location?.lng != null ? Number(location.lng) : null;
    const res = await c.env.DB.prepare(
      'INSERT INTO local_knowledge (category, description, location_lat, location_lng, village, media_url, submitted_by) VALUES (?, ?, ?, ?, ?, ?, ?)'
    )
      .bind(category, String(description), lat, lng, villageKey, mediaURL || null, auth.user.id)
      .run();
    const entry = await c.env.DB.prepare('SELECT * FROM local_knowledge WHERE id = ?').bind(res.meta.last_row_id).first();
    return c.json({ message: 'Knowledge entry added', entry: knowledgeToJSON(entry) }, 201);
  });

  app.put('/api/knowledge/:id', async (c) => {
    const auth = await requireAuth(c);
    if (auth.error) return auth.error;
    const id = c.req.param('id');
    const existing = await c.env.DB.prepare('SELECT * FROM local_knowledge WHERE id = ?').bind(id).first();
    if (!existing) return c.json({ message: 'Knowledge entry not found' }, 404);

    const body = await c.req.json().catch(() => ({}));
    const description = body.description ? String(body.description) : existing.description;
    const category = body.category && KNOWLEDGE_CATEGORIES.includes(body.category) ? body.category : existing.category;
    const village = body.village !== undefined ? body.village : existing.village;
    const lat = body.location?.lat != null ? Number(body.location.lat) : existing.location_lat;
    const lng = body.location?.lng != null ? Number(body.location.lng) : existing.location_lng;

    const history = safeParseArray(existing.history);
    history.push({
      description: existing.description,
      category: existing.category,
      village: existing.village,
      updatedAt: existing.last_updated,
      submittedBy: existing.submitted_by,
    });

    await c.env.DB.prepare(
      'UPDATE local_knowledge SET category = ?, village = ?, description = ?, location_lat = ?, location_lng = ?, history = ?, submitted_by = ?, last_updated = CURRENT_TIMESTAMP, updated_at = CURRENT_TIMESTAMP WHERE id = ?'
    )
      .bind(category, village, description, lat, lng, JSON.stringify(history), auth.user.id, id)
      .run();

    const updated = await c.env.DB.prepare('SELECT * FROM local_knowledge WHERE id = ?').bind(id).first();
    return c.json({ message: 'Knowledge entry updated', entry: knowledgeToJSON(updated) });
  });

  app.get('/api/knowledge', async (c) => {
    const auth = await requireAuth(c);
    if (auth.error) return auth.error;
    const village = c.req.query('village');
    const category = c.req.query('category');
    const search = c.req.query('search');

    let query = 'SELECT * FROM local_knowledge WHERE 1=1';
    const params = [];
    if (village) {
      query += ' AND LOWER(village) LIKE ?';
      params.push(`%${village.toLowerCase()}%`);
    }
    if (category) {
      query += ' AND category = ?';
      params.push(category);
    }
    if (search) {
      query += ' AND (LOWER(description) LIKE ? OR LOWER(village) LIKE ?)';
      const q = `%${search.toLowerCase()}%`;
      params.push(q, q);
    }
    query += ' ORDER BY last_updated DESC';

    const { results } = params.length
      ? await c.env.DB.prepare(query).bind(...params).all()
      : await c.env.DB.prepare(query).all();

    return c.json((results || []).map(knowledgeToJSON));
  });

  // Volunteer update
  app.post('/api/volunteer-update', async (c) => {
    const auth = await requireAuth(c, ['Volunteer']);
    if (auth.error) return auth.error;
    const body = await c.req.json().catch(() => ({}));
    const { category, description, location, village } = body;
    if (!category || !description) {
      return c.json({ message: 'category and description are required' }, 400);
    }
    const villageKey = village ? String(village).trim() : null;
    const existing = villageKey
      ? await c.env.DB.prepare('SELECT * FROM local_knowledge WHERE category = ? AND village = ?')
          .bind(category, villageKey)
          .first()
      : await c.env.DB.prepare('SELECT * FROM local_knowledge WHERE category = ? AND village IS NULL')
          .bind(category)
          .first();

    let entry;
    if (existing) {
      const lat = location?.lat != null ? Number(location.lat) : existing.location_lat;
      const lng = location?.lng != null ? Number(location.lng) : existing.location_lng;
      await c.env.DB.prepare(
        'UPDATE local_knowledge SET description = ?, location_lat = ?, location_lng = ?, submitted_by = ?, last_updated = CURRENT_TIMESTAMP, updated_at = CURRENT_TIMESTAMP WHERE id = ?'
      )
        .bind(String(description), lat, lng, auth.user.id, existing.id)
        .run();
      entry = await c.env.DB.prepare('SELECT * FROM local_knowledge WHERE id = ?').bind(existing.id).first();
    } else {
      const lat = location?.lat != null ? Number(location.lat) : null;
      const lng = location?.lng != null ? Number(location.lng) : null;
      const res = await c.env.DB.prepare(
        'INSERT INTO local_knowledge (category, description, location_lat, location_lng, village, submitted_by) VALUES (?, ?, ?, ?, ?, ?)'
      )
        .bind(category, String(description), lat, lng, villageKey, auth.user.id)
        .run();
      entry = await c.env.DB.prepare('SELECT * FROM local_knowledge WHERE id = ?').bind(res.meta.last_row_id).first();
    }
    return c.json({ message: 'Volunteer update saved', entry: knowledgeToJSON(entry) });
  });

  // Resource helpers
  async function upsertResource(db, ownerType, ownerId, resourceType, quantity, unit) {
    const existing = await db
      .prepare('SELECT * FROM resource_inventory WHERE owner_type = ? AND owner_id = ? AND resource_type = ?')
      .bind(ownerType, ownerId, resourceType)
      .first();
    if (existing) {
      await db
        .prepare('UPDATE resource_inventory SET quantity = ?, unit = COALESCE(?, unit), updated_at = CURRENT_TIMESTAMP WHERE id = ?')
        .bind(Number(quantity), unit || null, existing.id)
        .run();
      return db.prepare('SELECT * FROM resource_inventory WHERE id = ?').bind(existing.id).first();
    }
    const res = await db
      .prepare('INSERT INTO resource_inventory (owner_type, owner_id, resource_type, quantity, unit) VALUES (?, ?, ?, ?, ?)')
      .bind(ownerType, ownerId, resourceType, Number(quantity), unit || null)
      .run();
    return db.prepare('SELECT * FROM resource_inventory WHERE id = ?').bind(res.meta.last_row_id).first();
  }

  app.post('/api/hospital-update', async (c) => {
    const auth = await requireAuth(c, ['Hospital']);
    if (auth.error) return auth.error;
    const { resourceType, quantity, unit } = await c.req.json().catch(() => ({}));
    if (!resourceType || quantity === undefined) {
      return c.json({ message: 'resourceType and quantity are required' }, 400);
    }
    const updated = await upsertResource(c.env.DB, 'Hospital', auth.user.id, resourceType, quantity, unit);
    const jsonRes = resourceToJSON(updated);
    await broadcastEvent(c.env, 'resource-updated', jsonRes);
    return c.json({ message: 'Hospital resource updated', updated: jsonRes });
  });

  app.post('/api/ngo-inventory', async (c) => {
    const auth = await requireAuth(c, ['NGO']);
    if (auth.error) return auth.error;
    const { resourceType, quantity, unit } = await c.req.json().catch(() => ({}));
    if (!resourceType || quantity === undefined) {
      return c.json({ message: 'resourceType and quantity are required' }, 400);
    }
    const updated = await upsertResource(c.env.DB, 'NGO', auth.user.id, resourceType, quantity, unit);
    const jsonRes = resourceToJSON(updated);
    await broadcastEvent(c.env, 'resource-updated', jsonRes);
    return c.json({ message: 'NGO inventory updated', updated: jsonRes });
  });

  app.post('/api/camp-status', async (c) => {
    const auth = await requireAuth(c, ['Camp']);
    if (auth.error) return auth.error;
    const { resourceType, quantity, unit } = await c.req.json().catch(() => ({}));
    if (!resourceType || quantity === undefined) {
      return c.json({ message: 'resourceType and quantity are required' }, 400);
    }
    const updated = await upsertResource(c.env.DB, 'Camp', auth.user.id, resourceType, quantity, unit);
    const jsonRes = resourceToJSON(updated);
    await broadcastEvent(c.env, 'resource-updated', jsonRes);
    return c.json({ message: 'Camp status updated', updated: jsonRes });
  });

  app.get('/api/resources/me', async (c) => {
    const auth = await requireAuth(c, ['Hospital', 'NGO', 'Camp']);
    if (auth.error) return auth.error;
    const { results } = await c.env.DB.prepare(
      'SELECT * FROM resource_inventory WHERE owner_id = ? ORDER BY resource_type ASC'
    )
      .bind(auth.user.id)
      .all();
    return c.json((results || []).map(resourceToJSON));
  });

  app.put('/api/resources/me', async (c) => {
    const auth = await requireAuth(c, ['Hospital', 'NGO', 'Camp']);
    if (auth.error) return auth.error;
    const body = await c.req.json().catch(() => ({}));
    const items = Array.isArray(body.resources) ? body.resources : Array.isArray(body) ? body : [];
    if (items.length === 0) {
      return c.json({ message: 'resources array is required' }, 400);
    }
    const updatedList = [];
    for (const item of items) {
      if (!item.resourceType || item.quantity === undefined) continue;
      const row = await upsertResource(
        c.env.DB,
        auth.user.role,
        auth.user.id,
        String(item.resourceType),
        Number(item.quantity),
        item.unit ? String(item.unit) : null
      );
      updatedList.push(resourceToJSON(row));
    }
    await broadcastEvent(c.env, 'resource-updated', { ownerId: String(auth.user.id), resources: updatedList });
    return c.json({ message: 'Resources updated', resources: updatedList });
  });

  app.get('/api/resources', async (c) => {
    const auth = await requireAuth(c, ['RescueTeam', 'Admin']);
    if (auth.error) return auth.error;
    const { results } = await c.env.DB.prepare(
      `SELECT ri.*, u.name as owner_name, u.role as owner_role, u.location_lat as owner_lat, u.location_lng as owner_lng
       FROM resource_inventory ri
       LEFT JOIN users u ON ri.owner_id = u.id`
    ).all();
    return c.json((results || []).map(resourceToJSON));
  });

  // Camps & Hospitals (with resources, readable by every logged-in user)
  app.get('/api/camps-hospitals', async (c) => {
    const auth = await requireAuth(c);
    if (auth.error) return auth.error;
    const { results: owners } = await c.env.DB.prepare(
      "SELECT id, name, role, phone, location_lat, location_lng FROM users WHERE role IN ('Hospital', 'Camp', 'NGO') AND is_active = 1"
    ).all();
    const { results: resources } = await c.env.DB.prepare('SELECT * FROM resource_inventory').all();
    const byOwner = new Map();
    for (const r of resources || []) {
      if (!byOwner.has(r.owner_id)) byOwner.set(r.owner_id, []);
      byOwner.get(r.owner_id).push(resourceToJSON(r));
    }
    return c.json(
      (owners || []).map((o) => ({
        _id: String(o.id),
        name: o.name,
        role: o.role,
        phone: o.phone,
        location:
          o.location_lat != null && o.location_lng != null
            ? { lat: o.location_lat, lng: o.location_lng }
            : null,
        resources: byOwner.get(o.id) || [],
      }))
    );
  });

  app.get('/api/facilities', async (c) => {
    const auth = await requireAuth(c);
    if (auth.error) return auth.error;
    const { results } = await c.env.DB.prepare(
      "SELECT id, name, role, phone, location_lat, location_lng FROM users WHERE role IN ('Hospital', 'Camp', 'NGO') AND is_active = 1"
    ).all();
    return c.json(
      (results || []).map((row) => ({
        _id: String(row.id),
        name: row.name,
        role: row.role,
        phone: row.phone,
        location:
          row.location_lat != null && row.location_lng != null
            ? { lat: row.location_lat, lng: row.location_lng }
            : null,
      }))
    );
  });

  // Vehicles / Boats live GPS
  app.post('/api/vehicles/location', async (c) => {
    const auth = await requireAuth(c, ['Volunteer', 'RescueTeam', 'Admin']);
    if (auth.error) return auth.error;
    const body = await c.req.json().catch(() => ({}));
    const { location, label, vehicleType, active } = body;
    if (!location || location.lat == null || location.lng == null) {
      return c.json({ message: 'location {lat, lng} is required' }, 400);
    }
    const isActive = active === false ? 0 : 1;
    const vLabel = label || auth.user.name;
    const vType = vehicleType || 'Boat';

    await c.env.DB.prepare(
      `INSERT INTO vehicles (user_id, label, vehicle_type, location_lat, location_lng, active, updated_at)
       VALUES (?, ?, ?, ?, ?, ?, CURRENT_TIMESTAMP)
       ON CONFLICT(user_id) DO UPDATE SET
         label = excluded.label,
         vehicle_type = excluded.vehicle_type,
         location_lat = excluded.location_lat,
         location_lng = excluded.location_lng,
         active = excluded.active,
         updated_at = CURRENT_TIMESTAMP`
    )
      .bind(auth.user.id, String(vLabel), String(vType), Number(location.lat), Number(location.lng), isActive)
      .run();

    const vehicle = await c.env.DB.prepare('SELECT * FROM vehicles WHERE user_id = ?').bind(auth.user.id).first();
    const payload = {
      _id: String(vehicle.id),
      userId: String(vehicle.user_id),
      label: vehicle.label,
      vehicleType: vehicle.vehicle_type,
      location: { lat: vehicle.location_lat, lng: vehicle.location_lng },
      active: vehicle.active === 1,
      updatedAt: vehicle.updated_at,
    };
    await broadcastEvent(c.env, 'vehicle-updated', payload);
    return c.json({ message: 'Vehicle location updated', vehicle: payload });
  });

  app.get('/api/vehicles', async (c) => {
    const auth = await requireAuth(c);
    if (auth.error) return auth.error;
    const { results } = await c.env.DB.prepare('SELECT * FROM vehicles WHERE active = 1 ORDER BY updated_at DESC').all();
    return c.json(
      (results || []).map((v) => ({
        _id: String(v.id),
        userId: String(v.user_id),
        label: v.label,
        vehicleType: v.vehicle_type,
        location: { lat: v.location_lat, lng: v.location_lng },
        active: v.active === 1,
        updatedAt: v.updated_at,
      }))
    );
  });

  // Analytics
  app.get('/api/analytics', async (c) => {
    const auth = await requireAuth(c, ['Volunteer', 'RescueTeam', 'Admin']);
    if (auth.error) return auth.error;

    const { results: incidents } = await c.env.DB.prepare('SELECT * FROM incidents').all();
    const reportCountRow = await c.env.DB.prepare('SELECT COUNT(*) as c FROM evidence_reports').first();
    const rawReportsCount = reportCountRow ? reportCountRow.c : 0;

    const byStatus = { Open: 0, InProgress: 0, Resolved: 0 };
    const byPriority = { High: 0, Medium: 0, Low: 0 };
    const byNeed = {};
    const perHourMap = {};
    let totalConfidence = 0;

    for (const inc of incidents || []) {
      if (byStatus[inc.status] !== undefined) byStatus[inc.status]++;
      if (byPriority[inc.priority] !== undefined) byPriority[inc.priority]++;
      totalConfidence += inc.confidence_score || 0;
      for (const n of safeParseArray(inc.needs)) {
        byNeed[n] = (byNeed[n] || 0) + 1;
      }
      const hour = (inc.created_at || '').slice(0, 13) + ':00';
      if (hour.length > 5) {
        perHourMap[hour] = (perHourMap[hour] || 0) + 1;
      }
    }

    const totalIncidents = (incidents || []).length;
    const avgConfidence = totalIncidents > 0 ? Math.round((totalConfidence / totalIncidents) * 100) / 100 : 0;
    const duplicateReductionPct =
      rawReportsCount > 0 ? Math.round(((rawReportsCount - totalIncidents) / rawReportsCount) * 1000) / 10 : 0;

    return c.json({
      rawReportsCount,
      totalIncidents,
      duplicateReductionPct,
      avgConfidence,
      byStatus,
      byPriority,
      byNeed,
      incidentsPerHour: Object.entries(perHourMap)
        .sort(([a], [b]) => a.localeCompare(b))
        .map(([hour, count]) => ({ hour, count })),
    });
  });

  // Admin user management
  app.get('/api/responders', async (c) => {
    const auth = await requireAuth(c, ['RescueTeam', 'Admin']);
    if (auth.error) return auth.error;
    const { results } = await c.env.DB.prepare(
      "SELECT id, name, phone, role FROM users WHERE role IN ('RescueTeam', 'Volunteer') AND is_active = 1 ORDER BY role, name"
    ).all();
    return c.json((results || []).map((r) => ({ _id: String(r.id), name: r.name, phone: r.phone, role: r.role })));
  });

  app.get('/api/admin/users', async (c) => {
    const auth = await requireAuth(c, ['Admin']);
    if (auth.error) return auth.error;
    const { results } = await c.env.DB.prepare(
      'SELECT id, name, phone, role, location_lat, location_lng, is_active, created_at, updated_at FROM users ORDER BY id ASC'
    ).all();
    return c.json((results || []).map(userToJSON));
  });

  app.post('/api/admin/users', async (c) => {
    const auth = await requireAuth(c, ['Admin']);
    if (auth.error) return auth.error;
    const body = await c.req.json().catch(() => ({}));
    const { name, phone, password, role, location } = body;
    if (!name || !phone || !password || !ROLES.includes(role)) {
      return c.json({ message: 'Valid name, phone, password, and role are required' }, 400);
    }
    const existing = await c.env.DB.prepare('SELECT id FROM users WHERE phone = ?').bind(String(phone).trim()).first();
    if (existing) return c.json({ message: 'Phone number already registered' }, 409);

    const hashed = await hashPassword(String(password));
    const lat = location?.lat != null ? Number(location.lat) : null;
    const lng = location?.lng != null ? Number(location.lng) : null;
    const res = await c.env.DB.prepare(
      'INSERT INTO users (name, phone, password, role, location_lat, location_lng) VALUES (?, ?, ?, ?, ?, ?)'
    )
      .bind(String(name).trim(), String(phone).trim(), hashed, role, lat, lng)
      .run();
    const created = await c.env.DB.prepare(
      'SELECT id, name, phone, role, location_lat, location_lng, is_active, created_at, updated_at FROM users WHERE id = ?'
    )
      .bind(res.meta.last_row_id)
      .first();
    return c.json({ message: 'User created', user: userToJSON(created) }, 201);
  });

  app.patch('/api/admin/users/:id', async (c) => {
    const auth = await requireAuth(c, ['Admin']);
    if (auth.error) return auth.error;
    const id = c.req.param('id');
    const existing = await c.env.DB.prepare('SELECT * FROM users WHERE id = ?').bind(id).first();
    if (!existing) return c.json({ message: 'User not found' }, 404);

    const body = await c.req.json().catch(() => ({}));
    const nextRole = body.role && ROLES.includes(body.role) ? body.role : existing.role;
    const nextActive = body.isActive !== undefined ? (body.isActive ? 1 : 0) : existing.is_active;

    await c.env.DB.prepare('UPDATE users SET role = ?, is_active = ?, updated_at = CURRENT_TIMESTAMP WHERE id = ?')
      .bind(nextRole, nextActive, id)
      .run();

    const updated = await c.env.DB.prepare(
      'SELECT id, name, phone, role, location_lat, location_lng, is_active, created_at, updated_at FROM users WHERE id = ?'
    )
      .bind(id)
      .first();
    return c.json({ message: 'User updated', user: userToJSON(updated) });
  });

  return app;
}

const app = createApp();
export default app;
