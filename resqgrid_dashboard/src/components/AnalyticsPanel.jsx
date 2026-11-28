export default function AnalyticsPanel({ analytics, resources }) {
    if (!analytics) {
        return <p style={{ padding: 20 }}>Loading analytics...</p>;
    }

    const needEntries = Object.entries(analytics.byNeed || {});
    const maxNeed = Math.max(1, ...needEntries.map(([, v]) => v));

    return (
        <div style={{ padding: 20, maxWidth: 1100, margin: '0 auto' }}>
            <h2>CADERF Evidence &amp; Operations Analytics</h2>

            <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(190px, 1fr))', gap: 12, marginBottom: 24 }}>
                <div style={{ padding: 16, borderRadius: 8, border: '1px solid #cbd5e1' }}>
                    <div style={{ fontSize: 12, opacity: 0.7 }}>Raw Reports vs Clean Incidents</div>
                    <strong style={{ fontSize: 22 }}>
                        {analytics.rawReportsCount} &rarr; {analytics.totalIncidents}
                    </strong>
                    <div style={{ fontSize: 12, color: '#2a9d8f' }}>
                        {analytics.duplicateReductionPct}% noise reduction
                    </div>
                </div>
                <div style={{ padding: 16, borderRadius: 8, border: '1px solid #cbd5e1' }}>
                    <div style={{ fontSize: 12, opacity: 0.7 }}>Average Confidence</div>
                    <strong style={{ fontSize: 22 }}>{Math.round((analytics.avgConfidence || 0) * 100)}%</strong>
                </div>
                <div style={{ padding: 16, borderRadius: 8, border: '1px solid #cbd5e1' }}>
                    <div style={{ fontSize: 12, opacity: 0.7 }}>By Status</div>
                    <div>Open: {analytics.byStatus?.Open ?? 0}</div>
                    <div>InProgress: {analytics.byStatus?.InProgress ?? 0}</div>
                    <div>Resolved: {analytics.byStatus?.Resolved ?? 0}</div>
                </div>
                <div style={{ padding: 16, borderRadius: 8, border: '1px solid #cbd5e1' }}>
                    <div style={{ fontSize: 12, opacity: 0.7 }}>By Priority</div>
                    <div style={{ color: '#e63946' }}>High: {analytics.byPriority?.High ?? 0}</div>
                    <div style={{ color: '#f4a261' }}>Medium: {analytics.byPriority?.Medium ?? 0}</div>
                    <div style={{ color: '#2a9d8f' }}>Low: {analytics.byPriority?.Low ?? 0}</div>
                </div>
            </div>

            <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(300px, 1fr))', gap: 20 }}>
                <div style={{ padding: 16, borderRadius: 8, border: '1px solid #cbd5e1' }}>
                    <h3 style={{ marginTop: 0 }}>Incidents by Need</h3>
                    {needEntries.length === 0 ? (
                        <p>No need data yet.</p>
                    ) : (
                        needEntries.map(([need, count]) => (
                            <div key={need} style={{ marginBottom: 10 }}>
                                <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: 13 }}>
                                    <span>{need}</span>
                                    <strong>{count}</strong>
                                </div>
                                <div style={{ height: 8, background: '#e2e8f0', borderRadius: 4 }}>
                                    <div style={{ width: `${(count / maxNeed) * 100}%`, height: '100%', background: '#457b9d', borderRadius: 4 }} />
                                </div>
                            </div>
                        ))
                    )}
                </div>

                <div style={{ padding: 16, borderRadius: 8, border: '1px solid #cbd5e1' }}>
                    <h3 style={{ marginTop: 0 }}>Incidents Over Time (Hourly)</h3>
                    {(analytics.incidentsPerHour || []).length === 0 ? (
                        <p>No time-series data yet.</p>
                    ) : (
                        (analytics.incidentsPerHour || []).map((row) => (
                            <div key={row.hour} style={{ display: 'flex', justifyContent: 'space-between', padding: '4px 0', borderBottom: '1px solid #e2e8f0', fontSize: 13 }}>
                                <span>{row.hour}</span>
                                <strong>{row.count}</strong>
                            </div>
                        ))
                    )}
                </div>
            </div>

            <div style={{ marginTop: 20, padding: 16, borderRadius: 8, border: '1px solid #cbd5e1' }}>
                <h3 style={{ marginTop: 0 }}>Resources Overview ({resources.length} tracked items)</h3>
                <div style={{ display: 'flex', gap: 10, flexWrap: 'wrap' }}>
                    {resources.map((r) => (
                        <div
                            key={r._id}
                            style={{
                                padding: '8px 12px',
                                borderRadius: 6,
                                border: r.quantity <= 5 ? '1px solid #e63946' : '1px solid #cbd5e1',
                                background: r.quantity <= 5 ? '#fef2f2' : 'transparent',
                                color: r.quantity <= 5 ? '#991b1b' : 'inherit',
                                fontSize: 13,
                            }}
                        >
                            <strong>{r.ownerId?.name || r.ownerType}</strong>: {r.resourceType} = {r.quantity} {r.unit || ''}
                        </div>
                    ))}
                </div>
            </div>
        </div>
    );
}
