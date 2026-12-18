const stringSimilarity = require('string-similarity');
const { haversineDistance } = require('../../utils/geo');

const RADIUS_CONFIG = { Medical: 150, Rescue: 250, Medicine: 300, Water: 400, Food: 500 };
const DUPLICATE_SIM_THRESHOLD = 0.55;

function getRadius(evidenceType) {
    return RADIUS_CONFIG[evidenceType] || 300;
}

function textSim(a, b) {
    return stringSimilarity.compareTwoStrings(a.toLowerCase(), b.toLowerCase());
}

function processCaderf(reports) {
    const startTime = Date.now();
    const incidents = [];
    const used = new Set();

    for (let i = 0; i < reports.length; i++) {
        if (used.has(reports[i].id)) continue;
        const group = [reports[i]];
        used.add(reports[i].id);
        let hasConflict = false;

        for (let j = i + 1; j < reports.length; j++) {
            if (used.has(reports[j].id)) continue;
            if (reports[j].evidenceType !== reports[i].evidenceType) continue;

            const dist = haversineDistance(reports[i].location, reports[j].location);
            const radius = getRadius(reports[i].evidenceType);
            const sim = textSim(reports[i].description, reports[j].description);

            if (dist > radius * 2) continue;

            const diffRatio = Math.abs(reports[i].victimCount - reports[j].victimCount) /
                Math.max(reports[i].victimCount, reports[j].victimCount);
            const isConflict = diffRatio > 0.5 && dist < radius;

            if (dist <= radius && sim >= DUPLICATE_SIM_THRESHOLD) {
                group.push(reports[j]);
                used.add(reports[j].id);
                if (isConflict) hasConflict = true;
            } else if (isConflict) {
                group.push(reports[j]);
                used.add(reports[j].id);
                hasConflict = true;
            }
        }

        const cleanCounts = group.filter((r) => !r.isNoisy).map((r) => r.victimCount);
        const counts = cleanCounts.length > 0 ? cleanCounts : group.map((r) => r.victimCount);
        const estimatedVictims = Math.round(counts.reduce((a, b) => a + b, 0) / counts.length);

        incidents.push({
            reportIds: group.map((r) => r.id),
            groundTruthEventIds: new Set(group.map((r) => r.groundTruthEventId)),
            village: null,
            evidenceType: reports[i].evidenceType,
            estimatedVictims,
            hasConflict,
        });
    }

    const endTime = Date.now();
    return { incidents, processingTimeMs: endTime - startTime };
}

module.exports = { processCaderf };
