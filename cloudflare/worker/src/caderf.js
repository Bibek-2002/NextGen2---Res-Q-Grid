// CADERF (Context-Aware Disaster Evidence Reconciliation Framework) Engine for Cloudflare D1

export const RADIUS_CONFIG = {
  Medical: 150,
  Rescue: 250,
  Medicine: 300,
  Water: 400,
  Food: 500,
};

export const TIME_WINDOW_MS = 48 * 60 * 60 * 1000;
export const DUPLICATE_SIM_THRESHOLD = 0.55;
export const SUPPORT_SIM_THRESHOLD = 0.2;
export const UPDATE_SIM_THRESHOLD = 0.15;
export const MERGE_RELATIONS = new Set(['Duplicate', 'Supports', 'Updates', 'Completes']);

// Seeded West Bengal & Punjab (LPU/Phagwara) regions for zero-cost reverse-geocoding
export const KNOWN_VILLAGES = [
  { name: 'Balarampur', lat: 22.9868, lng: 87.8550 },
  { name: 'Raina', lat: 23.0667, lng: 87.8833 },
  { name: 'Seharabazar', lat: 23.0890, lng: 87.8610 },
  { name: 'Khandaghosh', lat: 23.1333, lng: 87.7667 },
  { name: 'Burdwan', lat: 23.2324, lng: 87.8615 },
  { name: 'Memari', lat: 23.1750, lng: 88.1050 },
  { name: 'LPU Campus, Phagwara', lat: 31.2510, lng: 75.6998 },
  { name: 'Law Gate, Phagwara', lat: 31.2545, lng: 75.6930 },
  { name: 'Phagwara', lat: 31.2240, lng: 75.7708 },
  { name: 'Jalandhar', lat: 31.3260, lng: 75.5762 },
];

export function getRadius(evidenceType) {
  return RADIUS_CONFIG[evidenceType] || 300;
}

export function haversineDistance(loc1, loc2) {
  if (!loc1 || !loc2 || loc1.lat == null || loc1.lng == null || loc2.lat == null || loc2.lng == null) {
    return Infinity;
  }
  const R = 6371000;
  const toRad = (deg) => (deg * Math.PI) / 180;
  const dLat = toRad(loc2.lat - loc1.lat);
  const dLng = toRad(loc2.lng - loc1.lng);
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(loc1.lat)) * Math.cos(toRad(loc2.lat)) * Math.sin(dLng / 2) ** 2;
  return R * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

export function extractVictimCount(text) {
  if (!text) return null;
  const match = String(text).match(/(\d+)\s*(people|persons|victims|villagers)/i);
  return match ? parseInt(match[1], 10) : null;
}

export function getReportVictimCount(report) {
  if (report.victim_count != null && Number.isFinite(Number(report.victim_count))) {
    return Number(report.victim_count);
  }
  if (report.victimCount != null && Number.isFinite(Number(report.victimCount))) {
    return Number(report.victimCount);
  }
  return extractVictimCount(report.description);
}

// Dice coefficient string similarity (matches string-similarity npm package)
export function textSim(a = '', b = '') {
  const s1 = String(a || '').toLowerCase().replace(/\s+/g, '');
  const s2 = String(b || '').toLowerCase().replace(/\s+/g, '');
  if (!s1 || !s2) return 0;
  if (s1 === s2) return 1;
  if (s1.length < 2 || s2.length < 2) return 0;

  const bigrams = new Map();
  for (let i = 0; i < s1.length - 1; i++) {
    const bi = s1.substring(i, i + 2);
    bigrams.set(bi, (bigrams.get(bi) || 0) + 1);
  }
  let intersect = 0;
  for (let i = 0; i < s2.length - 1; i++) {
    const bi = s2.substring(i, i + 2);
    const count = bigrams.get(bi) || 0;
    if (count > 0) {
      bigrams.set(bi, count - 1);
      intersect++;
    }
  }
  return (2.0 * intersect) / (s1.length - 1 + s2.length - 1);
}

export function detectRelationship(reportA, reportB) {
  const locA = { lat: reportA.location_lat ?? reportA.location?.lat, lng: reportA.location_lng ?? reportA.location?.lng };
  const locB = { lat: reportB.location_lat ?? reportB.location?.lat, lng: reportB.location_lng ?? reportB.location?.lng };
  const distance = haversineDistance(locA, locB);
  const typeA = reportA.evidence_type ?? reportA.evidenceType;
  const typeB = reportB.evidence_type ?? reportB.evidenceType;
  const radius = getRadius(typeA);
  const timeA = new Date(reportA.timestamp || reportA.created_at || Date.now()).getTime();
  const timeB = new Date(reportB.timestamp || reportB.created_at || Date.now()).getTime();
  const timeDiff = Math.abs(timeA - timeB);
  const sameType = typeA === typeB;
  const descA = reportA.description || '';
  const descB = reportB.description || '';
  const sim = textSim(descA, descB);

  if (distance > radius * 2 || timeDiff > TIME_WINDOW_MS) {
    return { type: 'Unrelated', distance, sim };
  }

  const countA = getReportVictimCount(reportA);
  const countB = getReportVictimCount(reportB);
  if (countA != null && countB != null && Math.max(countA, countB) > 0) {
    const diffRatio = Math.abs(countA - countB) / Math.max(countA, countB);
    if (diffRatio > 0.5 && distance < radius) {
      return { type: 'Conflicts', distance, sim, countA, countB };
    }
  }

  if (
    /resolved|rescued|safe now|evacuated|reached hospital|all clear/i.test(descA) ||
    /resolved|rescued|safe now|evacuated|reached hospital|all clear/i.test(descB)
  ) {
    if (distance <= radius * 1.5) {
      return { type: 'Completes', distance, sim };
    }
  }

  if (sameType && distance <= radius && sim >= DUPLICATE_SIM_THRESHOLD) {
    return { type: 'Duplicate', distance, sim };
  }

  if (
    distance <= radius &&
    sim >= UPDATE_SIM_THRESHOLD &&
    /update|now|currently|still|increased|decreased|more people|fewer/i.test(descA)
  ) {
    return { type: 'Updates', distance, sim };
  }

  if (distance <= radius * 1.5 && sim >= SUPPORT_SIM_THRESHOLD) {
    return { type: 'Supports', distance, sim };
  }

  return { type: 'Unrelated', distance, sim };
}

export function computeConfidence(reports) {
  const sourceTypes = new Set(reports.map((r) => r.source));
  let score = Math.min(sourceTypes.size * 0.2, 0.8);
  score += Math.min(reports.length, 5) * 0.04;
  const hasConflict = reports.some((r) => r.status === 'Conflicting');
  if (hasConflict) score *= 0.7;
  return Math.min(Math.round(score * 100) / 100, 1);
}

export function relationRank(type) {
  if (type === 'Duplicate') return 4;
  if (type === 'Completes') return 3;
  if (type === 'Updates') return 2;
  if (type === 'Supports') return 1;
  return 0;
}

export function safeParseArray(val) {
  if (!val) return [];
  if (Array.isArray(val)) return val;
  try {
    const parsed = JSON.parse(val);
    return Array.isArray(parsed) ? parsed : [];
  } catch {
    return [];
  }
}

export async function lookupNearestVillage(db, lat, lng) {
  if (lat == null || lng == null) return null;
  const loc = { lat: Number(lat), lng: Number(lng) };
  let bestName = null;
  let bestDist = 10000; // within 10km

  for (const v of KNOWN_VILLAGES) {
    const d = haversineDistance(loc, v);
    if (d < bestDist) {
      bestDist = d;
      bestName = v.name;
    }
  }

  try {
    const { results } = await db
      .prepare('SELECT village, location_lat, location_lng FROM local_knowledge WHERE village IS NOT NULL AND location_lat IS NOT NULL AND location_lng IS NOT NULL')
      .all();
    for (const row of results || []) {
      const d = haversineDistance(loc, { lat: row.location_lat, lng: row.location_lng });
      if (d < bestDist) {
        bestDist = d;
        bestName = row.village;
      }
    }
  } catch {
    // Fallback to static list if query fails
  }

  return bestName;
}

export async function reconcileNewReport(db, reportId) {
  const newReport = await db.prepare('SELECT * FROM evidence_reports WHERE id = ?').bind(reportId).first();
  if (!newReport) return null;

  const since = new Date(Date.now() - TIME_WINDOW_MS).toISOString();
  const { results: candidates } = await db
    .prepare('SELECT * FROM evidence_reports WHERE id != ? AND evidence_type = ? AND created_at >= ?')
    .bind(reportId, newReport.evidence_type, since)
    .all();

  let bestMatch = null;
  let bestRelation = null;
  let conflictMatch = null;
  let hasConflict = false;

  for (const candidate of candidates || []) {
    const relation = detectRelationship(newReport, candidate);

    if (relation.type === 'Conflicts') {
      hasConflict = true;
      if (!conflictMatch && candidate.linked_incident) {
        conflictMatch = candidate;
      }
    }

    if (MERGE_RELATIONS.has(relation.type)) {
      const better =
        !bestMatch ||
        relationRank(relation.type) > relationRank(bestRelation.type) ||
        (relationRank(relation.type) === relationRank(bestRelation.type) && relation.sim > bestRelation.sim);
      if (better) {
        bestMatch = candidate;
        bestRelation = relation;
      }
    }
  }

  const linkCandidate = bestMatch || conflictMatch;
  let incident = null;
  if (linkCandidate && linkCandidate.linked_incident) {
    incident = await db.prepare('SELECT * FROM incidents WHERE id = ?').bind(linkCandidate.linked_incident).first();
  }

  function finalStatus() {
    if (hasConflict) return 'Conflicting';
    if (bestRelation && bestRelation.type === 'Duplicate') return 'Duplicate';
    return 'Reconciled';
  }

  if (incident) {
    await db
      .prepare("UPDATE evidence_reports SET status = ?, linked_incident = ?, updated_at = CURRENT_TIMESTAMP WHERE id = ?")
      .bind(finalStatus(), incident.id, reportId)
      .run();

    const relatedReports = safeParseArray(incident.related_reports);
    if (!relatedReports.includes(reportId)) {
      relatedReports.push(reportId);
    }

    let estimatedVictims = incident.estimated_victims;
    const count = getReportVictimCount(newReport);
    if (
      count != null &&
      !hasConflict &&
      (!estimatedVictims || count > estimatedVictims || (bestRelation && bestRelation.type === 'Updates'))
    ) {
      estimatedVictims = count;
    }

    const needs = safeParseArray(incident.needs);
    if (!needs.includes(newReport.evidence_type)) {
      needs.push(newReport.evidence_type);
    }

    let status = incident.status;
    if (bestRelation && bestRelation.type === 'Completes' && !hasConflict) {
      status = 'Resolved';
    }

    const timeline = safeParseArray(incident.timeline);
    const relationLabel = bestRelation ? bestRelation.type : 'Reconciled';
    timeline.push({
      timestamp: new Date().toISOString(),
      actor: newReport.source,
      action: hasConflict
        ? `Conflicting evidence added (reported count differs): "${newReport.description || newReport.evidence_type}"`
        : `${relationLabel} evidence added: "${newReport.description || newReport.evidence_type}"`,
    });

    const { results: allReports } = await db
      .prepare('SELECT * FROM evidence_reports WHERE linked_incident = ?')
      .bind(incident.id)
      .all();
    const confidence = computeConfidence(allReports || []);

    await db
      .prepare(
        "UPDATE incidents SET estimated_victims = ?, needs = ?, status = ?, timeline = ?, related_reports = ?, confidence_score = ?, updated_at = CURRENT_TIMESTAMP WHERE id = ?"
      )
      .bind(
        estimatedVictims,
        JSON.stringify(needs),
        status,
        JSON.stringify(timeline),
        JSON.stringify(relatedReports),
        confidence,
        incident.id
      )
      .run();

    incident = await db.prepare('SELECT * FROM incidents WHERE id = ?').bind(incident.id).first();
  } else {
    const count = getReportVictimCount(newReport);
    const priority = ['Medical', 'Rescue'].includes(newReport.evidence_type) ? 'High' : 'Medium';
    const village = await lookupNearestVillage(db, newReport.location_lat, newReport.location_lng);
    const timeline = JSON.stringify([
      {
        timestamp: new Date().toISOString(),
        actor: newReport.source,
        action: `Incident created from report: "${newReport.description || newReport.evidence_type}"`,
      },
    ]);
    const needs = JSON.stringify([newReport.evidence_type]);
    const status = hasConflict ? 'Conflicting' : 'Reconciled';
    const confidence = computeConfidence([{ ...newReport, status }]);

    const res = await db
      .prepare(
        'INSERT INTO incidents (location_lat, location_lng, village, estimated_victims, needs, status, priority, timeline, related_reports, confidence_score) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)'
      )
      .bind(
        newReport.location_lat,
        newReport.location_lng,
        village,
        count,
        needs,
        'Open',
        priority,
        timeline,
        JSON.stringify([reportId]),
        confidence
      )
      .run();

    const incidentId = res.meta.last_row_id;

    await db
      .prepare("UPDATE evidence_reports SET status = ?, linked_incident = ?, updated_at = CURRENT_TIMESTAMP WHERE id = ?")
      .bind(status, incidentId, reportId)
      .run();

    incident = await db.prepare('SELECT * FROM incidents WHERE id = ?').bind(incidentId).first();
  }

  return incident;
}
