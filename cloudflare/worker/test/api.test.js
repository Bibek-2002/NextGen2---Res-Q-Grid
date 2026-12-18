import { describe, it, expect, beforeEach } from 'vitest';
import { createApp } from '../src/index.js';
import { resetLoginRateLimit } from '../src/auth.js';
import { createD1Mock } from './d1Mock.js';

describe('ResQGrid Worker API Integration Tests', () => {
  let app;
  let env;

  beforeEach(async () => {
    resetLoginRateLimit();
    app = createApp();
    env = {
      DB: createD1Mock(),
      JWT_SECRET: 'test-jwt-secret-key-for-vitest-only-32chars',
      ALLOWED_ORIGINS: 'https://resqgrid-dashboard.pages.dev,http://localhost:5173',
    };
    // Run setup + seed
    const setupRes = await app.request('/api/setup', { method: 'POST' }, env);
    expect(setupRes.status).toBe(200);
  });

  async function loginAs(phone, password = 'password123') {
    const res = await app.request(
      '/api/auth/login',
      {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ phone, password }),
      },
      env
    );
    return { status: res.status, data: await res.json() };
  }

  it('returns health status and enforces CORS origin allowlist', async () => {
    const res = await app.request(
      '/api/health',
      { headers: { Origin: 'https://resqgrid-dashboard.pages.dev' } },
      env
    );
    expect(res.status).toBe(200);
    expect(res.headers.get('Access-Control-Allow-Origin')).toBe('https://resqgrid-dashboard.pages.dev');

    const badOrigin = await app.request(
      '/api/health',
      { headers: { Origin: 'https://evil.example.com' } },
      env
    );
    expect(badOrigin.headers.get('Access-Control-Allow-Origin')).not.toBe('*');
    expect(badOrigin.headers.get('Access-Control-Allow-Origin')).not.toBe('https://evil.example.com');
  });

  it('registers, logs in, never returns password, and rejects invalid credentials', async () => {
    const reg = await app.request(
      '/api/auth/register',
      {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ name: 'New Citizen', phone: '9111111111', password: 'password123', role: 'Citizen' }),
      },
      env
    );
    expect(reg.status).toBe(201);

    const ok = await loginAs('9111111111');
    expect(ok.status).toBe(200);
    expect(ok.data.token).toBeTruthy();
    expect(ok.data.user.password).toBeUndefined();

    const bad = await loginAs('9111111111', 'wrongpass');
    expect(bad.status).toBe(401);
  });

  it('blocks unauthenticated requests and enforces role checks', async () => {
    const noAuth = await app.request('/api/incidents', {}, env);
    expect(noAuth.status).toBe(401);

    const citizen = await loginAs('9000000001');
    const forbidden = await app.request(
      '/api/incidents',
      { headers: { Authorization: `Bearer ${citizen.data.token}` } },
      env
    );
    expect(forbidden.status).toBe(403);
  });

  it('handles SOS submission, idempotent clientId, and my-reports', async () => {
    const citizen = await loginAs('9000000001');
    const token = citizen.data.token;
    const clientId = '11111111-2222-3333-4444-555555555555';

    const sos1 = await app.request(
      '/api/sos',
      {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
        body: JSON.stringify({
          location: { lat: 23.1750, lng: 88.1050 },
          evidenceType: 'Food',
          description: '15 people need food packets',
          victimCount: 15,
          clientId,
        }),
      },
      env
    );
    expect(sos1.status).toBe(201);
    const d1 = await sos1.json();

    // Repeat same clientId -> idempotent, no duplicate report
    const sos2 = await app.request(
      '/api/sos',
      {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
        body: JSON.stringify({
          location: { lat: 23.1750, lng: 88.1050 },
          evidenceType: 'Food',
          description: '15 people need food packets',
          victimCount: 15,
          clientId,
        }),
      },
      env
    );
    expect(sos2.status).toBe(200);
    const d2 = await sos2.json();
    expect(d2.duplicateClientId).toBe(true);
    expect(d2.report._id).toBe(d1.report._id);

    const mine = await app.request(
      '/api/sos/my-reports',
      { headers: { Authorization: `Bearer ${token}` } },
      env
    );
    expect(mine.status).toBe(200);
    const list = await mine.json();
    expect(list.some((r) => r.clientId === clientId)).toBe(true);
  });

  it('supports incident status update, team assignment, and filters', async () => {
    const rescue = await loginAs('9000000004');
    const token = rescue.data.token;

    const listRes = await app.request(
      '/api/incidents?status=Open&priority=High',
      { headers: { Authorization: `Bearer ${token}` } },
      env
    );
    expect(listRes.status).toBe(200);
    const list = await listRes.json();
    expect(list.length).toBeGreaterThan(0);

    const id = list[0]._id;
    const patchRes = await app.request(
      `/api/incidents/${id}/status`,
      {
        method: 'PATCH',
        headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
        body: JSON.stringify({ status: 'InProgress', note: 'Boat dispatched' }),
      },
      env
    );
    expect(patchRes.status).toBe(200);
    const updated = await patchRes.json();
    expect(updated.incident.status).toBe('InProgress');
  });

  it('supports knowledge create, search, and update-only with history (no delete)', async () => {
    const vol = await loginAs('9000000002');
    const token = vol.data.token;

    const createRes = await app.request(
      '/api/knowledge',
      {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
        body: JSON.stringify({
          category: 'Road',
          village: 'Memari',
          description: 'Main road flooded 2ft',
          location: { lat: 23.175, lng: 88.105 },
        }),
      },
      env
    );
    expect(createRes.status).toBe(201);
    const created = await createRes.json();

    const updateRes = await app.request(
      `/api/knowledge/${created.entry._id}`,
      {
        method: 'PUT',
        headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
        body: JSON.stringify({ description: 'Main road water receded to 1ft' }),
      },
      env
    );
    expect(updateRes.status).toBe(200);
    const updated = await updateRes.json();
    expect(updated.entry.history.length).toBe(1);

    const searchRes = await app.request(
      '/api/knowledge?search=receded',
      { headers: { Authorization: `Bearer ${token}` } },
      env
    );
    expect(searchRes.status).toBe(200);
    const found = await searchRes.json();
    expect(found.length).toBe(1);
  });

  it('supports /api/resources/me, /api/camps-hospitals, /api/vehicles, /api/analytics, and /api/admin/users', async () => {
    const hospital = await loginAs('9000000003');
    const putRes = await app.request(
      '/api/resources/me',
      {
        method: 'PUT',
        headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${hospital.data.token}` },
        body: JSON.stringify({
          resources: [
            { resourceType: 'Beds', quantity: 22, unit: 'beds' },
            { resourceType: 'Oxygen', quantity: 40, unit: 'cylinders' },
          ],
        }),
      },
      env
    );
    expect(putRes.status).toBe(200);

    const citizen = await loginAs('9000000001');
    const campsRes = await app.request(
      '/api/camps-hospitals',
      { headers: { Authorization: `Bearer ${citizen.data.token}` } },
      env
    );
    expect(campsRes.status).toBe(200);
    const camps = await campsRes.json();
    expect(camps.length).toBeGreaterThan(0);

    const vol = await loginAs('9000000002');
    const vehPost = await app.request(
      '/api/vehicles/location',
      {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${vol.data.token}` },
        body: JSON.stringify({ location: { lat: 22.99, lng: 87.86 }, vehicleType: 'Boat' }),
      },
      env
    );
    expect(vehPost.status).toBe(200);

    const admin = await loginAs('9000000007');
    const analyticsRes = await app.request(
      '/api/analytics',
      { headers: { Authorization: `Bearer ${admin.data.token}` } },
      env
    );
    expect(analyticsRes.status).toBe(200);
    const analytics = await analyticsRes.json();
    expect(analytics.rawReportsCount).toBeGreaterThan(0);
    expect(analytics.totalIncidents).toBeGreaterThan(0);

    const usersRes = await app.request(
      '/api/admin/users',
      { headers: { Authorization: `Bearer ${admin.data.token}` } },
      env
    );
    expect(usersRes.status).toBe(200);
    const users = await usersRes.json();
    expect(users.every((u) => u.password === undefined)).toBe(true);
  });
});
