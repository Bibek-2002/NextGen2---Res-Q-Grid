const villages = [
    { name: 'Balarampur', lat: 22.99, lng: 87.86 },
    { name: 'Madhabdihi', lat: 23.05, lng: 87.90 },
    { name: 'Raina', lat: 23.10, lng: 87.75 },
    { name: 'Katwa', lat: 23.65, lng: 88.13 },
    { name: 'Nabadwip', lat: 23.40, lng: 88.37 },
];

const sources = ['Citizen', 'Volunteer', 'Hospital', 'Drone'];
const evidenceTypes = ['Rescue', 'Food', 'Water', 'Medicine', 'Medical'];

function randomBetween(min, max) {
    return Math.random() * (max - min) + min;
}

function jitterLocation(base, maxOffsetMeters = 100) {
    // Roughly convert meters to degrees (approx, good enough for simulation)
    const offsetDeg = maxOffsetMeters / 111000;
    return {
        lat: base.lat + randomBetween(-offsetDeg, offsetDeg),
        lng: base.lng + randomBetween(-offsetDeg, offsetDeg),
    };
}

// Simulated ground-truth: real number of incidents = number of (village, evidenceType) pairs we generate as "events"
function generateReports(totalReports = 1000, numRealEvents = 40) {
    const groundTruthEvents = [];
    for (let i = 0; i < numRealEvents; i++) {
        const village = villages[Math.floor(Math.random() * villages.length)];
        const evidenceType = evidenceTypes[Math.floor(Math.random() * evidenceTypes.length)];
        const realVictimCount = Math.floor(randomBetween(3, 50));
        const eventLocation = jitterLocation(village, 800);
        groundTruthEvents.push({
            id: i,
            village: village.name,
            location: eventLocation,
            evidenceType,
            realVictimCount,
            baseTime: Date.now() - Math.floor(randomBetween(0, 48 * 60 * 60 * 1000)),
        });
    }

    const reports = [];
    let reportId = 0;

    for (const event of groundTruthEvents) {
        // Har real-event ke liye 5-40 reports generate karo (duplicate/noisy reports simulate karne ke liye)
        const numReportsForEvent = Math.floor(randomBetween(5, 40));
        for (let j = 0; j < numReportsForEvent; j++) {
            const source = sources[Math.floor(Math.random() * sources.length)];
            const loc = jitterLocation(event.location);
            // 85% reports sahi count ke paas hote hain, 15% noisy/conflicting hote hain (real-world jaisa)
            const isNoisy = Math.random() < 0.15;
            const victimCount = isNoisy
                ? Math.floor(randomBetween(1, 100))
                : Math.floor(event.realVictimCount * randomBetween(0.85, 1.15));

            reports.push({
                id: reportId++,
                groundTruthEventId: event.id,
                source,
                location: loc,
                evidenceType: event.evidenceType,
                description: `${victimCount} people need ${event.evidenceType.toLowerCase()} in ${event.village}`,
                timestamp: event.baseTime + Math.floor(randomBetween(0, 6 * 60 * 60 * 1000)),
                victimCount,
                isNoisy,
            });
        }
    }

    // Baaki reports random noise ke roop me (bilkul unrelated single reports)
    while (reports.length < totalReports) {
        const village = villages[Math.floor(Math.random() * villages.length)];
        const evidenceType = evidenceTypes[Math.floor(Math.random() * evidenceTypes.length)];
        const victimCount = Math.floor(randomBetween(1, 30));
        reports.push({
            id: reportId++,
            groundTruthEventId: null, // no matching real event - genuinely isolated report
            source: sources[Math.floor(Math.random() * sources.length)],
            location: jitterLocation(village, 2000),
            evidenceType,
            description: `${victimCount} people need ${evidenceType.toLowerCase()}`,
            timestamp: Date.now() - Math.floor(randomBetween(0, 48 * 60 * 60 * 1000)),
            victimCount,
            isNoisy: false,
        });
    }

    return { reports, groundTruthEvents };
}

module.exports = { generateReports };
