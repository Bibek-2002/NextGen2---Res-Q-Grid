const { haversineDistance } = require('../../utils/geo');

const RADIUS = 500;
const SOURCE_WEIGHTS = { Hospital: 1.0, Volunteer: 0.8, Drone: 0.7, Citizen: 0.5 };

function processWeightedFusion(reports) {
    const startTime = Date.now();
    const incidents = [];
    const used = new Set();

    for (let i = 0; i < reports.length; i++) {
        if (used.has(reports[i].id)) continue;
        const group = [reports[i]];
        used.add(reports[i].id);

        for (let j = i + 1; j < reports.length; j++) {
            if (used.has(reports[j].id)) continue;
            if (reports[j].evidenceType !== reports[i].evidenceType) continue;
            const dist = haversineDistance(reports[i].location, reports[j].location);
            if (dist <= RADIUS) {
                group.push(reports[j]);
                used.add(reports[j].id);
            }
        }

        // Weighted average - source-reliability ke hisaab se
        let weightedSum = 0;
        let totalWeight = 0;
        for (const r of group) {
            const w = SOURCE_WEIGHTS[r.source] || 0.5;
            weightedSum += r.victimCount * w;
            totalWeight += w;
        }
        const estimatedVictims = Math.round(weightedSum / totalWeight);

        incidents.push({
            reportIds: group.map((r) => r.id),
            groundTruthEventIds: new Set(group.map((r) => r.groundTruthEventId)),
            village: null,
            evidenceType: reports[i].evidenceType,
            estimatedVictims,
        });
    }

    const endTime = Date.now();
    return { incidents, processingTimeMs: endTime - startTime };
}

module.exports = { processWeightedFusion };
