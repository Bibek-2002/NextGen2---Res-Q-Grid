function processRaw(reports) {
    const startTime = Date.now();
    const incidents = reports.map((r) => ({
        reportIds: [r.id],
        groundTruthEventIds: new Set([r.groundTruthEventId]),
        village: null,
        evidenceType: r.evidenceType,
        estimatedVictims: r.victimCount,
    }));
    const endTime = Date.now();
    return { incidents, processingTimeMs: endTime - startTime };
}

module.exports = { processRaw };
