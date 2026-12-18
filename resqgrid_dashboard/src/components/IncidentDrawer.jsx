import { useState } from 'react';

export default function IncidentDrawer({ incident, onClose, onStatusChange, onAssign }) {
    const [note, setNote] = useState('');
    const [team, setTeam] = useState(incident?.assignedTeam || 'NDRF Team 1');
    const [busy, setBusy] = useState(false);

    if (!incident) return null;

    const reports = incident.relatedReports || [];
    const timeline = incident.timeline || [];
    const hasConflict = reports.some((r) => r.status === 'Conflicting');
    const confidencePct = Math.round((incident.confidenceScore || 0) * 100);

    async function handleStatus(status) {
        setBusy(true);
        try {
            await onStatusChange(incident._id, status, note.trim() || undefined);
            setNote('');
        } finally {
            setBusy(false);
        }
    }

    async function handleAssign() {
        setBusy(true);
        try {
            await onAssign(incident._id, team.trim() || 'Rescue Team');
        } finally {
            setBusy(false);
        }
    }

    return (
        <div
            style={{
                position: 'fixed',
                top: 0,
                right: 0,
                width: 'min(440px, 100vw)',
                height: '100vh',
                background: 'var(--bg-card, #ffffff)',
                color: 'var(--text-primary, #111827)',
                boxShadow: '-6px 0 24px rgba(0,0,0,0.2)',
                zIndex: 1200,
                overflowY: 'auto',
                padding: 20,
                boxSizing: 'border-box',
            }}
        >
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 12 }}>
                <h3 style={{ margin: 0 }}>{incident.village || 'Incident Detail'}</h3>
                <button onClick={onClose} style={{ padding: '4px 10px', cursor: 'pointer' }}>Close</button>
            </div>

            <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap', marginBottom: 12 }}>
                <span style={{ padding: '3px 8px', borderRadius: 4, background: '#fee2e2', color: '#991b1b', fontSize: 12 }}>
                    Priority: {incident.priority}
                </span>
                <span style={{ padding: '3px 8px', borderRadius: 4, background: '#e0f2fe', color: '#075985', fontSize: 12 }}>
                    Status: {incident.status}
                </span>
                <span style={{ padding: '3px 8px', borderRadius: 4, background: '#f3f4f6', color: '#1f2937', fontSize: 12 }}>
                    Victims: {incident.estimatedVictims ?? '?'}
                </span>
            </div>

            <div style={{ marginBottom: 12 }}>
                <div style={{ fontSize: 13, marginBottom: 4 }}>Confidence: {confidencePct}%</div>
                <div style={{ height: 8, background: '#e5e7eb', borderRadius: 4, overflow: 'hidden' }}>
                    <div
                        style={{
                            width: `${confidencePct}%`,
                            height: '100%',
                            background: confidencePct >= 65 ? '#2a9d8f' : '#f4a261',
                        }}
                    />
                </div>
            </div>

            {hasConflict && (
                <div style={{ padding: 10, background: '#fef2f2', border: '1px solid #ef4444', borderRadius: 6, color: '#991b1b', marginBottom: 12, fontSize: 13 }}>
                    Conflict flagged: linked reports disagree on victim count (&gt;50% difference).
                </div>
            )}

            <div style={{ marginBottom: 14 }}>
                <input
                    type="text"
                    placeholder="Add optional timeline note..."
                    value={note}
                    onChange={(e) => setNote(e.target.value)}
                    style={{ width: '100%', padding: 8, marginBottom: 8, boxSizing: 'border-box' }}
                />
                <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
                    <button disabled={busy} onClick={() => handleStatus('Open')}>Mark Open</button>
                    <button disabled={busy} onClick={() => handleStatus('InProgress')}>In Progress</button>
                    <button disabled={busy} onClick={() => handleStatus('Resolved')}>Resolve</button>
                </div>
            </div>

            <div style={{ display: 'flex', gap: 8, marginBottom: 18 }}>
                <input
                    type="text"
                    value={team}
                    onChange={(e) => setTeam(e.target.value)}
                    placeholder="Assign team name"
                    style={{ flex: 1, padding: 8 }}
                />
                <button disabled={busy} onClick={handleAssign}>Assign</button>
            </div>

            <h4>Related Raw Reports ({reports.length})</h4>
            {reports.length === 0 ? (
                <p style={{ fontSize: 13, opacity: 0.7 }}>No linked reports.</p>
            ) : (
                reports.map((r) => (
                    <div key={r._id} style={{ border: '1px solid #cbd5e1', borderRadius: 6, padding: 10, marginBottom: 8 }}>
                        <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: 12, fontWeight: 'bold' }}>
                            <span>{r.source} • {r.evidenceType}</span>
                            <span style={{ color: r.status === 'Conflicting' ? '#e63946' : '#2a9d8f' }}>{r.status}</span>
                        </div>
                        <div style={{ fontSize: 13, marginTop: 4 }}>{r.description || 'No description'}</div>
                    </div>
                ))
            )}

            <h4>Timeline ({timeline.length})</h4>
            {timeline.map((t, idx) => (
                <div key={idx} style={{ borderLeft: '2px solid #94a3b8', paddingLeft: 10, marginBottom: 10 }}>
                    <div style={{ fontSize: 13, fontWeight: 600 }}>{t.action}</div>
                    <div style={{ fontSize: 11, opacity: 0.7 }}>{t.actor} • {t.timestamp || ''}</div>
                </div>
            ))}
        </div>
    );
}
