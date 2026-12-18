import { describe, it, expect, beforeEach } from 'vitest';
import {
  detectRelationship,
  computeConfidence,
  reconcileNewReport,
  getRadius,
  TIME_WINDOW_MS,
} from '../src/caderf.js';
import { ensureSchema } from '../src/seed.js';
import { createD1Mock } from './d1Mock.js';

describe('CADERF Engine Unit Tests', () => {
  let db;

  beforeEach(async () => {
    db = createD1Mock();
    await ensureSchema(db);
    await db
      .prepare('INSERT INTO users (name, phone, password, role) VALUES (?, ?, ?, ?)')
      .bind('Citizen 1', '9000000001', 'salt:hash', 'Citizen')
      .run();
    await db
      .prepare('INSERT INTO users (name, phone, password, role) VALUES (?, ?, ?, ?)')
      .bind('Volunteer 1', '9000000002', 'salt:hash', 'Volunteer')
      .run();
  });

  it('uses adaptive radius per evidenceType', () => {
    expect(getRadius('Medical')).toBe(150);
    expect(getRadius('Rescue')).toBe(250);
    expect(getRadius('Medicine')).toBe(300);
    expect(getRadius('Water')).toBe(400);
    expect(getRadius('Food')).toBe(500);
  });

  it('merges duplicate reports into a single incident', async () => {
    const r1 = await db
      .prepare(
        'INSERT INTO evidence_reports (source, submitted_by, location_lat, location_lng, evidence_type, description, victim_count) VALUES (?, ?, ?, ?, ?, ?, ?)'
      )
      .bind('Citizen', 1, 22.9868, 87.8550, 'Rescue', '20 people stuck on rooftop near school', 20)
      .run();
    const inc1 = await reconcileNewReport(db, r1.meta.last_row_id);

    const r2 = await db
      .prepare(
        'INSERT INTO evidence_reports (source, submitted_by, location_lat, location_lng, evidence_type, description, victim_count) VALUES (?, ?, ?, ?, ?, ?, ?)'
      )
      .bind('Volunteer', 2, 22.9870, 87.8552, 'Rescue', '20 people stuck on rooftop near school', 20)
      .run();
    const inc2 = await reconcileNewReport(db, r2.meta.last_row_id);

    expect(inc2.id).toBe(inc1.id);
    const { results: incidents } = await db.prepare('SELECT * FROM incidents').all();
    expect(incidents.length).toBe(1);
    const rep2 = await db.prepare('SELECT status FROM evidence_reports WHERE id = ?').bind(r2.meta.last_row_id).first();
    expect(rep2.status).toBe('Duplicate');
  });

  it('merges supporting reports from different sources and boosts confidence', async () => {
    const r1 = await db
      .prepare(
        'INSERT INTO evidence_reports (source, submitted_by, location_lat, location_lng, evidence_type, description, victim_count) VALUES (?, ?, ?, ?, ?, ?, ?)'
      )
      .bind('Citizen', 1, 22.9868, 87.8550, 'Rescue', '20 people stuck on rooftop near school', 20)
      .run();
    const inc1 = await reconcileNewReport(db, r1.meta.last_row_id);

    const r2 = await db
      .prepare(
        'INSERT INTO evidence_reports (source, submitted_by, location_lat, location_lng, evidence_type, description, victim_count) VALUES (?, ?, ?, ?, ?, ?, ?)'
      )
      .bind('Volunteer', 2, 22.9871, 87.8554, 'Rescue', 'Confirmed 20 people on rooftop waiting for boat', 20)
      .run();
    const inc2 = await reconcileNewReport(db, r2.meta.last_row_id);

    expect(inc2.id).toBe(inc1.id);
    expect(inc2.confidence_score).toBeGreaterThan(inc1.confidence_score);
  });

  it('flags conflict WITHOUT spawning a new incident, drops confidence, and keeps estimatedVictims', async () => {
    const r1 = await db
      .prepare(
        'INSERT INTO evidence_reports (source, submitted_by, location_lat, location_lng, evidence_type, description, victim_count) VALUES (?, ?, ?, ?, ?, ?, ?)'
      )
      .bind('Citizen', 1, 22.9868, 87.8550, 'Rescue', '20 people stuck on rooftop', 20)
      .run();
    await reconcileNewReport(db, r1.meta.last_row_id);

    const r2 = await db
      .prepare(
        'INSERT INTO evidence_reports (source, submitted_by, location_lat, location_lng, evidence_type, description, victim_count) VALUES (?, ?, ?, ?, ?, ?, ?)'
      )
      .bind('Volunteer', 2, 22.9869, 87.8551, 'Rescue', 'Confirmed 20 people stuck on rooftop', 20)
      .run();
    const beforeConflict = await reconcileNewReport(db, r2.meta.last_row_id);

    const r3 = await db
      .prepare(
        'INSERT INTO evidence_reports (source, submitted_by, location_lat, location_lng, evidence_type, description, victim_count) VALUES (?, ?, ?, ?, ?, ?, ?)'
      )
      .bind('Citizen', 1, 22.9868, 87.8550, 'Rescue', 'Only 5 people stuck here', 5)
      .run();
    const afterConflict = await reconcileNewReport(db, r3.meta.last_row_id);

    const { results: incidents } = await db.prepare('SELECT * FROM incidents').all();
    expect(incidents.length).toBe(1);
    expect(afterConflict.id).toBe(beforeConflict.id);
    expect(afterConflict.estimated_victims).toBe(20);
    expect(afterConflict.confidence_score).toBeLessThan(beforeConflict.confidence_score);

    const rep3 = await db.prepare('SELECT status FROM evidence_reports WHERE id = ?').bind(r3.meta.last_row_id).first();
    expect(rep3.status).toBe('Conflicting');
    const timeline = JSON.parse(afterConflict.timeline);
    expect(timeline.length).toBe(3);
  });

  it('creates a new incident for far-away unrelated reports', async () => {
    const r1 = await db
      .prepare(
        'INSERT INTO evidence_reports (source, submitted_by, location_lat, location_lng, evidence_type, description) VALUES (?, ?, ?, ?, ?, ?)'
      )
      .bind('Citizen', 1, 22.9868, 87.8550, 'Medical', 'Need ambulance at Balarampur')
      .run();
    await reconcileNewReport(db, r1.meta.last_row_id);

    // 5km away (> 2 * 150m)
    const r2 = await db
      .prepare(
        'INSERT INTO evidence_reports (source, submitted_by, location_lat, location_lng, evidence_type, description) VALUES (?, ?, ?, ?, ?, ?)'
      )
      .bind('Citizen', 1, 23.0667, 87.8833, 'Medical', 'Need ambulance at Raina')
      .run();
    await reconcileNewReport(db, r2.meta.last_row_id);

    const { results: incidents } = await db.prepare('SELECT * FROM incidents').all();
    expect(incidents.length).toBe(2);
  });

  it('treats reports outside 48h window as Unrelated', () => {
    const now = Date.now();
    const a = {
      location_lat: 22.9868,
      location_lng: 87.8550,
      evidence_type: 'Rescue',
      description: '20 people stuck on rooftop',
      timestamp: new Date(now).toISOString(),
    };
    const b = {
      location_lat: 22.9868,
      location_lng: 87.8550,
      evidence_type: 'Rescue',
      description: '20 people stuck on rooftop',
      timestamp: new Date(now - TIME_WINDOW_MS - 60000).toISOString(),
    };
    const rel = detectRelationship(a, b);
    expect(rel.type).toBe('Unrelated');
  });

  it('applies 0.7 conflict penalty in computeConfidence', () => {
    const clean = computeConfidence([{ source: 'Citizen', status: 'Reconciled' }, { source: 'Volunteer', status: 'Reconciled' }]);
    const conflicted = computeConfidence([{ source: 'Citizen', status: 'Reconciled' }, { source: 'Volunteer', status: 'Conflicting' }]);
    expect(conflicted).toBeLessThan(clean);
  });
});
