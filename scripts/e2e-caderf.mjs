/**
 * End-to-End CADERF & Role-Based API Verification Script
 *
 * Usage:
 *   node scripts/e2e-caderf.mjs                  # Runs in-process against Hono + SQLite D1Mock
 *   node scripts/e2e-caderf.mjs --url https://resqgrid-api.bibekgorai2002.workers.dev
 */
import assert from 'node:assert/strict';
import { createApp } from '../cloudflare/worker/src/index.js';
import { resetLoginRateLimit } from '../cloudflare/worker/src/auth.js';
import { createD1Mock } from '../cloudflare/worker/test/d1Mock.js';

const urlArgIdx = process.argv.indexOf('--url');
const remoteBaseUrl = urlArgIdx !== -1 ? process.argv[urlArgIdx + 1]?.replace(/\/+$/, '') : null;

let app = null;
let env = null;

if (!remoteBaseUrl) {
  resetLoginRateLimit();
  app = createApp();
  env = {
    DB: createD1Mock(),
    JWT_SECRET: 'e2e-test-secret-key-32-characters-min',
    ALLOWED_ORIGINS: 'http://localhost:5173',
  };
}

async function req(path, { method = 'GET', token = null, body = null } = {}) {
  const headers = { 'Content-Type': 'application/json' };
  if (token) headers.Authorization = `Bearer ${token}`;
  const init = { method, headers, body: body ? JSON.stringify(body) : undefined };

  const res = remoteBaseUrl
    ? await fetch(`${remoteBaseUrl}${path}`, init)
    : await app.request(path, init, env);

  const text = await res.text();
  let data = null;
  try {
    data = JSON.parse(text);
  } catch {
    data = { raw: text };
  }
  return { status: res.status, data };
}

async function login(phone) {
  const r = await req('/api/auth/login', {
    method: 'POST',
    body: { phone, password: 'password123' },
  });
  assert.equal(r.status, 200, `Login failed for ${phone}: ${JSON.stringify(r.data)}`);
  assert.ok(r.data.token, `Missing token for ${phone}`);
  assert.equal(r.data.user.password, undefined, 'Password leaked in login response');
  return r.data;
}

async function main() {
  console.log(remoteBaseUrl ? `Running E2E against ${remoteBaseUrl}` : 'Running E2E against in-process Worker + D1Mock');

  // 1. Health & Setup
  const health = await req('/api/health');
  assert.equal(health.status, 200);
  if (!remoteBaseUrl) {
    const setup = await req('/api/setup', { method: 'POST' });
    assert.equal(setup.status, 200);
  }

  // 2. Login as all 7 roles
  const roles = [
    ['Citizen', '9000000001'],
    ['Volunteer', '9000000002'],
    ['Hospital', '9000000003'],
    ['RescueTeam', '9000000004'],
    ['NGO', '9000000005'],
    ['Camp', '9000000006'],
    ['Admin', '9000000007'],
  ];
  const sessions = {};
  for (const [role, phone] of roles) {
    const s = await login(phone);
    assert.equal(s.user.role, role);
    sessions[role] = s.token;
  }
  console.log('✓ All 7 role logins passed');

  // 3. Role restriction check
  const citizenBlocked = await req('/api/incidents', { token: sessions.Citizen });
  assert.equal(citizenBlocked.status, 403, 'Citizen must not list all incidents');
  console.log('✓ Role-based access control enforced (Citizen -> 403 on /api/incidents)');

  // 4. 3-Report CADERF Conflict Scenario
  const lat = 22.9120;
  const lng = 87.7450;
  const cid1 = `e2e-${Date.now()}-1`;

  const r1 = await req('/api/sos', {
    method: 'POST',
    token: sessions.Citizen,
    body: {
      location: { lat, lng },
      evidenceType: 'Rescue',
      description: '20 people trapped on school roof by flood water',
      victimCount: 20,
      clientId: cid1,
    },
  });
  assert.equal(r1.status, 201);
  const incId = r1.data.incident._id;
  const conf1 = r1.data.incident.confidenceScore;

  // Idempotent repeat of cid1
  const r1Dup = await req('/api/sos', {
    method: 'POST',
    token: sessions.Citizen,
    body: {
      location: { lat, lng },
      evidenceType: 'Rescue',
      description: '20 people trapped on school roof by flood water',
      victimCount: 20,
      clientId: cid1,
    },
  });
  assert.equal(r1Dup.status, 200);
  assert.equal(r1Dup.data.duplicateClientId, true);

  // Report 2: Volunteer confirms 20 victims via /api/sos
  const r2 = await req('/api/sos', {
    method: 'POST',
    token: sessions.Volunteer,
    body: {
      location: { lat: lat + 0.0001, lng: lng + 0.0001 },
      evidenceType: 'Rescue',
      description: 'Volunteer confirmed 20 people stranded on school roof need boat',
      victimCount: 20,
      clientId: `e2e-${Date.now()}-2`,
    },
  });
  assert.equal(r2.status, 201);
  assert.equal(r2.data.incident._id, incId, 'Volunteer confirmation must merge into same incident');
  const conf2 = r2.data.incident.confidenceScore;
  assert.ok(conf2 >= conf1, 'Confidence should increase or stay high on corroboration');

  // Report 3: Conflicting victim count (5 vs 20 -> >50% diff)
  const r3 = await req('/api/sos', {
    method: 'POST',
    token: sessions.Citizen,
    body: {
      location: { lat, lng },
      evidenceType: 'Rescue',
      description: 'Only 5 people are actually on that roof',
      victimCount: 5,
      clientId: `e2e-${Date.now()}-3`,
    },
  });
  assert.equal(r3.status, 201);
  assert.equal(r3.data.incident._id, incId, 'Conflict must NOT spawn a new incident');
  assert.equal(r3.data.report.status, 'Conflicting', 'Report 3 must be flagged Conflicting');
  assert.equal(r3.data.incident.estimatedVictims, 20, 'estimatedVictims must NOT be overwritten on conflict');
  assert.ok(r3.data.incident.confidenceScore < conf2, 'Confidence must drop (x0.7) on conflict');
  assert.equal(r3.data.incident.timeline.length, 3, 'Timeline must have 3 entries');
  console.log('✓ 3-report CADERF conflict scenario + idempotency passed');

  // 5. Status PATCH & Analytics
  const patchBad = await req(`/api/incidents/${incId}/status`, {
    method: 'PATCH',
    token: sessions.Citizen,
    body: { status: 'InProgress' },
  });
  assert.equal(patchBad.status, 403);

  const patchOk = await req(`/api/incidents/${incId}/status`, {
    method: 'PATCH',
    token: sessions.RescueTeam,
    body: { status: 'InProgress', note: 'Boat team dispatched' },
  });
  assert.equal(patchOk.status, 200);
  assert.equal(patchOk.data.incident.status, 'InProgress');

  const analytics = await req('/api/analytics', { token: sessions.Admin });
  assert.equal(analytics.status, 200);
  assert.ok(analytics.data.totalIncidents >= 1);
  assert.ok(analytics.data.rawReportsCount >= 3);
  console.log('✓ Status PATCH & Analytics passed');

  console.log('\nALL E2E CHECKS PASSED!');
}

main().catch((err) => {
  console.error('E2E FAILED:', err);
  process.exit(1);
});
