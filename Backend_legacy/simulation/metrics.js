// Har method ke output-incidents ko ground-truth ke against measure karta hai

function evaluateMethod(incidents, totalReports) {
    let correctlyMatchedReports = 0;
    let contaminationCount = 0;
    const eventToIncidents = new Map();

    incidents.forEach((incident, idx) => {
        const realEventIds = [...incident.groundTruthEventIds].filter((id) => id !== null);
        const uniqueRealEvents = new Set(realEventIds);

        // Contamination - agar ek incident me 2+ alag real-events mix hain, to ye galat-merge hai
        if (uniqueRealEvents.size > 1) {
            contaminationCount++;
        }

        // Fragmentation tracking
        for (const eventId of uniqueRealEvents) {
            if (!eventToIncidents.has(eventId)) eventToIncidents.set(eventId, new Set());
            eventToIncidents.get(eventId).add(idx);
        }

        // Agar incident clean hai (sirf ek real-event, ya sirf noise), to victim-accuracy measure karo
        if (uniqueRealEvents.size <= 1) {
            correctlyMatchedReports += incident.reportIds.length;
        }
    });

    // Fragmentation - average kitne incidents me ek real-event split hua (ideal = 1.0)
    let fragmentationTotal = 0;
    for (const [, incidentSet] of eventToIncidents) {
        fragmentationTotal += incidentSet.size;
    }
    const avgFragmentation = eventToIncidents.size > 0
        ? fragmentationTotal / eventToIncidents.size
        : 0;

    const purityRate = correctlyMatchedReports / totalReports;
    const contaminationRate = contaminationCount / incidents.length;
    const duplicateReductionRate = 1 - (incidents.length / totalReports);

    return {
        totalIncidents: incidents.length,
        avgFragmentation: Number(avgFragmentation.toFixed(2)),
        contaminationRate: Number((contaminationRate * 100).toFixed(1)),
        purityRate: Number((purityRate * 100).toFixed(1)),
        duplicateReductionRate: Number((duplicateReductionRate * 100).toFixed(1)),
    };
}

module.exports = { evaluateMethod };
