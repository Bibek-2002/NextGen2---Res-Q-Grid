const { haversineDistance } = require('../../utils/geo');

const RADIUS = 500; // fixed radius, sabhi evidenceTypes ke liye same (naive)

function processMajorityVote(reports) {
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

        // Majority vote - victim-count ka median lo (simple statistical baseline)
        const counts = group.map((r) => r.victimCount).sort((a, b) => a - b);
        const median = counts[Math.floor(counts.length / 2)];

        incidents.push({
            reportIds: group.map((r) => r.id),
            groundTruthEventIds: new Set(group.map((r) => r.groundTruthEventId)),
            village: null,
            evidenceType: reports[i].evidenceType,
            estimatedVictims: median,
        });
    }

    const endTime = Date.now();
    return { incidents, processingTimeMs: endTime - startTime };
}

module.exports = { processMajorityVote };
