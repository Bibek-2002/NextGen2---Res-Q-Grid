const { generateReports } = require('./generateData');
const { processRaw } = require('./methods/rawReports');
const { processMajorityVote } = require('./methods/majorityVote');
const { processWeightedFusion } = require('./methods/weightedFusion');
const { processCaderf } = require('./methods/caderfMethod');
const { evaluateMethod } = require('./metrics');

function runComparison() {
    console.log('Generating simulated disaster data...\n');
    const { reports, groundTruthEvents } = generateReports(1000, 40);
    console.log(`Total reports: ${reports.length}, Ground-truth events: ${groundTruthEvents.length}\n`);

    const methods = [
        { name: 'Raw Reports', fn: processRaw },
        { name: 'Majority Vote', fn: processMajorityVote },
        { name: 'Weighted Fusion', fn: processWeightedFusion },
        { name: 'CADERF', fn: processCaderf },
    ];

    const results = [];

    for (const method of methods) {
        const { incidents, processingTimeMs } = method.fn(reports);
        const metrics = evaluateMethod(incidents, reports.length);
        results.push({ method: method.name, ...metrics, processingTimeMs });
    }

    console.log('=== COMPARISON RESULTS ===\n');
    console.table(results);

    return results;
}

runComparison();

module.exports = { runComparison };
