import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { MapContainer, TileLayer, Marker, Popup, CircleMarker, useMap } from 'react-leaflet';
import { useNavigate } from 'react-router-dom';
import L from 'leaflet';
import 'leaflet.heat';
import {
    getIncidents,
    getResources,
    getFacilities,
    getVehicles,
    getAnalytics,
    getKnowledge,
    addKnowledge,
    updateKnowledge,
    getAdminUsers,
    createAdminUser,
    updateAdminUser,
    updateIncidentStatus,
    assignIncident,
    getWsUrl,
} from '../services/api';
import IncidentDrawer from '../components/IncidentDrawer';
import AnalyticsPanel from '../components/AnalyticsPanel';
import KnowledgePanel from '../components/KnowledgePanel';
import AdminPanel from '../components/AdminPanel';

delete L.Icon.Default.prototype._getIconUrl;
L.Icon.Default.mergeOptions({
    iconRetinaUrl: 'https://unpkg.com/leaflet@1.9.4/dist/images/marker-icon-2x.png',
    iconUrl: 'https://unpkg.com/leaflet@1.9.4/dist/images/marker-icon.png',
    shadowUrl: 'https://unpkg.com/leaflet@1.9.4/dist/images/marker-shadow.png',
});

function priorityColor(priority) {
    if (priority === 'High') return '#e63946';
    if (priority === 'Medium') return '#f4a261';
    return '#2a9d8f';
}

function facilityIcon(role) {
    const color = role === 'Hospital' ? '#c1121f' : role === 'Camp' ? '#457b9d' : '#2a9d8f';
    const label = role === 'Hospital' ? 'H' : role === 'Camp' ? 'C' : 'N';
    return L.divIcon({
        className: '',
        html: `<div style="background:${color};color:#fff;width:22px;height:22px;border-radius:50%;border:2px solid #fff;box-shadow:0 0 4px rgba(0,0,0,0.5);display:flex;align-items:center;justify-content:center;font-size:11px;font-weight:bold">${label}</div>`,
        iconSize: [22, 22],
        iconAnchor: [11, 11],
    });
}

function vehicleIcon() {
    return L.divIcon({
        className: '',
        html: `<div style="background:#1d4ed8;color:#fff;width:20px;height:20px;border-radius:4px;border:2px solid #fff;display:flex;align-items:center;justify-content:center;font-size:10px;font-weight:bold">B</div>`,
        iconSize: [20, 20],
        iconAnchor: [10, 10],
    });
}

function HeatmapLayer({ points, enabled }) {
    const map = useMap();
    const layerRef = useRef(null);

    useEffect(() => {
        if (layerRef.current) {
            map.removeLayer(layerRef.current);
            layerRef.current = null;
        }
        if (enabled && points.length > 0) {
            layerRef.current = L.heatLayer(points, { radius: 35, blur: 25 }).addTo(map);
        }
        return () => {
            if (layerRef.current) map.removeLayer(layerRef.current);
        };
    }, [points, enabled, map]);

    return null;
}

function FitBoundsHelper({ points }) {
    const map = useMap();
    const fittedRef = useRef(false);
    useEffect(() => {
        if (!fittedRef.current && points.length > 1) {
            const bounds = L.latLngBounds(points);
            map.fitBounds(bounds, { padding: [40, 40], maxZoom: 13 });
            fittedRef.current = true;
        }
    }, [points, map]);
    return null;
}

export default function Dashboard() {
    const navigate = useNavigate();
    const token = localStorage.getItem('token');
    const userName = localStorage.getItem('userName') || 'Responder';
    const userRole = localStorage.getItem('userRole') || 'RescueTeam';

    const [tab, setTab] = useState('map');
    const [darkMode, setDarkMode] = useState(false);
    const [wsConnected, setWsConnected] = useState(false);

    const [incidents, setIncidents] = useState([]);
    const [resources, setResources] = useState([]);
    const [facilities, setFacilities] = useState([]);
    const [vehicles, setVehicles] = useState([]);
    const [analytics, setAnalytics] = useState(null);
    const [knowledge, setKnowledge] = useState([]);
    const [adminUsers, setAdminUsers] = useState([]);

    const [selectedIncident, setSelectedIncident] = useState(null);
    const [loading, setLoading] = useState(true);
    const [error, setError] = useState(null);

    // Filters & Map toggles
    const [searchText, setSearchText] = useState('');
    const [statusFilter, setStatusFilter] = useState('');
    const [priorityFilter, setPriorityFilter] = useState('');
    const [needFilter, setNeedFilter] = useState('');
    const [sortBy, setSortBy] = useState('priority');
    const [showHeatmap, setShowHeatmap] = useState(true);
    const [showFacilities, setShowFacilities] = useState(true);
    const [showVehicles, setShowVehicles] = useState(true);

    const handleAuthError = useCallback((err) => {
        if (err?.response?.status === 401) {
            localStorage.clear();
            navigate('/');
        }
    }, [navigate]);

    const loadAll = useCallback(async () => {
        if (!token) return;
        setError(null);
        try {
            const [incData, resData, facData, vehData, anaData, knowData] = await Promise.all([
                getIncidents(token),
                getResources(token),
                getFacilities(token),
                getVehicles(token),
                getAnalytics(token),
                getKnowledge(token),
            ]);
            setIncidents(incData);
            setResources(resData);
            setFacilities(facData);
            setVehicles(vehData);
            setAnalytics(anaData);
            setKnowledge(knowData);
            if (userRole === 'Admin') {
                const users = await getAdminUsers(token);
                setAdminUsers(users);
            }
        } catch (err) {
            handleAuthError(err);
            setError('Could not load dashboard data');
        } finally {
            setLoading(false);
        }
    }, [token, userRole, handleAuthError]);

    useEffect(() => {
        if (!token) {
            navigate('/');
            return undefined;
        }
        const timer = setTimeout(() => {
            void loadAll();
        }, 0);
        return () => clearTimeout(timer);
    }, [token, navigate, loadAll]);

    // Native WebSocket + auto-reconnect + 15s fallback polling
    useEffect(() => {
        if (!token) return undefined;
        let ws = null;
        let reconnectTimer = null;
        let closed = false;

        function connect() {
            if (closed) return;
            try {
                ws = new WebSocket(getWsUrl());
                ws.onopen = () => setWsConnected(true);
                ws.onmessage = (evt) => {
                    try {
                        const msg = JSON.parse(evt.data);
                        if (['incident-updated', 'resource-updated', 'vehicle-updated'].includes(msg.event)) {
                            void loadAll();
                        }
                    } catch {
                        // ignore
                    }
                };
                ws.onclose = () => {
                    setWsConnected(false);
                    if (!closed) {
                        reconnectTimer = window.setTimeout(connect, 5000);
                    }
                };
                ws.onerror = () => {
                    ws?.close();
                };
            } catch {
                setWsConnected(false);
            }
        }

        connect();
        const fallback = window.setInterval(() => { void loadAll(); }, 15000);
        return () => {
            closed = true;
            window.clearInterval(fallback);
            if (reconnectTimer) window.clearTimeout(reconnectTimer);
            ws?.close();
        };
    }, [token, loadAll]);

    const filteredIncidents = useMemo(() => {
        const list = incidents.filter((inc) => {
            if (statusFilter && inc.status !== statusFilter) return false;
            if (priorityFilter && inc.priority !== priorityFilter) return false;
            if (needFilter && !(inc.needs || []).includes(needFilter)) return false;
            if (searchText.trim()) {
                const q = searchText.toLowerCase();
                const matchVillage = (inc.village || '').toLowerCase().includes(q);
                const matchNeeds = (inc.needs || []).join(',').toLowerCase().includes(q);
                if (!matchVillage && !matchNeeds) return false;
            }
            return true;
        });

        const rank = { High: 1, Medium: 2, Low: 3 };
        return [...list].sort((a, b) => {
            if (sortBy === 'victims') return (b.estimatedVictims || 0) - (a.estimatedVictims || 0);
            if (sortBy === 'recent') return new Date(b.updatedAt || 0) - new Date(a.updatedAt || 0);
            return (rank[a.priority] || 9) - (rank[b.priority] || 9);
        });
    }, [incidents, statusFilter, priorityFilter, needFilter, searchText, sortBy]);

    const groupedResources = useMemo(() => {
        const groups = { Hospital: [], Camp: [], NGO: [] };
        for (const r of resources) {
            const key = groups[r.ownerType] ? r.ownerType : 'NGO';
            groups[key].push(r);
        }
        return groups;
    }, [resources]);

    const validIncidents = filteredIncidents.filter((i) => i.location?.lat != null && i.location?.lng != null);
    const validFacilities = facilities.filter((f) => f.location?.lat != null && f.location?.lng != null);
    const validVehicles = vehicles.filter((v) => v.location?.lat != null && v.location?.lng != null);
    const allPoints = [
        ...validIncidents.map((i) => [i.location.lat, i.location.lng]),
        ...validFacilities.map((f) => [f.location.lat, f.location.lng]),
    ];

    async function handleStatusChange(id, status, note) {
        const res = await updateIncidentStatus(token, id, status, note);
        setSelectedIncident(res.incident);
        await loadAll();
    }

    async function handleAssign(id, team) {
        const res = await assignIncident(token, id, team);
        setSelectedIncident(res.incident);
        await loadAll();
    }

    function exportCsv() {
        const headers = ['ID', 'Village', 'Priority', 'Status', 'Victims', 'Confidence', 'Needs', 'UpdatedAt'];
        const rows = filteredIncidents.map((i) => [
            i._id,
            `"${(i.village || 'Unknown').replace(/"/g, '""')}"`,
            i.priority,
            i.status,
            i.estimatedVictims ?? '',
            Math.round((i.confidenceScore || 0) * 100) + '%',
            `"${(i.needs || []).join('; ')}"`,
            i.updatedAt || '',
        ]);
        const csv = [headers.join(','), ...rows.map((r) => r.join(','))].join('\n');
        const blob = new Blob([csv], { type: 'text/csv;charset=utf-8;' });
        const url = URL.createObjectURL(blob);
        const a = document.createElement('a');
        a.href = url;
        a.download = 'resqgrid-incidents.csv';
        a.click();
        URL.revokeObjectURL(url);
    }

    function handleLogout() {
        localStorage.clear();
        navigate('/');
    }

    const themeStyle = {
        '--bg-card': darkMode ? '#1e293b' : '#ffffff',
        '--text-primary': darkMode ? '#f8fafc' : '#0f172a',
        background: darkMode ? '#0f172a' : '#f8fafc',
        color: darkMode ? '#f8fafc' : '#0f172a',
        minHeight: '100vh',
        display: 'flex',
        flexDirection: 'column',
    };

    return (
        <div style={themeStyle}>
            <header style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', padding: '10px 16px', borderBottom: '1px solid #cbd5e1', flexWrap: 'wrap', gap: 10 }}>
                <div style={{ display: 'flex', alignItems: 'center', gap: 12 }}>
                    <strong style={{ fontSize: 18 }}>ResQGrid Command</strong>
                    <span style={{ fontSize: 12, padding: '3px 8px', borderRadius: 12, background: wsConnected ? '#dcfce7' : '#fef3c7', color: wsConnected ? '#166534' : '#92400e' }}>
                        {wsConnected ? 'Live' : 'Reconnecting'}
                    </span>
                </div>

                <div style={{ display: 'flex', gap: 6, flexWrap: 'wrap' }}>
                    <button onClick={() => setTab('map')}>Map &amp; Incidents</button>
                    <button onClick={() => setTab('analytics')}>Analytics</button>
                    <button onClick={() => setTab('knowledge')}>Local Knowledge</button>
                    {userRole === 'Admin' && <button onClick={() => setTab('admin')}>Admin</button>}
                    <button onClick={() => setDarkMode(!darkMode)}>{darkMode ? 'Light' : 'Dark'}</button>
                    <button onClick={loadAll}>Refresh</button>
                    <button onClick={handleLogout}>Logout ({userName})</button>
                </div>
            </header>

            {tab === 'analytics' && <AnalyticsPanel analytics={analytics} resources={resources} />}

            {tab === 'knowledge' && (
                <KnowledgePanel
                    entries={knowledge}
                    onAdd={async (p) => { await addKnowledge(token, p); await loadAll(); }}
                    onUpdate={async (id, p) => { await updateKnowledge(token, id, p); await loadAll(); }}
                    onFilter={async (f) => { const data = await getKnowledge(token, f); setKnowledge(data); }}
                />
            )}

            {tab === 'admin' && userRole === 'Admin' && (
                <AdminPanel
                    users={adminUsers}
                    onCreateUser={async (p) => { await createAdminUser(token, p); await loadAll(); }}
                    onUpdateUser={async (id, p) => { await updateAdminUser(token, id, p); await loadAll(); }}
                />
            )}

            {tab === 'map' && (
                <div style={{ display: 'flex', flex: 1, minHeight: 0, flexWrap: 'wrap' }}>
                    <aside style={{ width: 'min(410px, 100vw)', maxHeight: 'calc(100vh - 56px)', overflowY: 'auto', borderRight: '1px solid #cbd5e1', padding: 14, boxSizing: 'border-box' }}>
                        {analytics && (
                            <div style={{ padding: 10, borderRadius: 8, background: darkMode ? '#1e293b' : '#e0f2fe', marginBottom: 12, fontSize: 13 }}>
                                <strong>CADERF Noise Reduction:</strong> {analytics.rawReportsCount} raw reports &rarr; {analytics.totalIncidents} clean incidents ({analytics.duplicateReductionPct}% merged)
                            </div>
                        )}

                        <div style={{ display: 'flex', gap: 6, marginBottom: 8 }}>
                            <input
                                type="text"
                                placeholder="Search village or need..."
                                value={searchText}
                                onChange={(e) => setSearchText(e.target.value)}
                                style={{ flex: 1, padding: 6 }}
                            />
                            <button onClick={exportCsv}>Export CSV</button>
                        </div>

                        <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 6, marginBottom: 12 }}>
                            <select value={statusFilter} onChange={(e) => setStatusFilter(e.target.value)}>
                                <option value="">All Status</option>
                                <option value="Open">Open</option>
                                <option value="InProgress">InProgress</option>
                                <option value="Resolved">Resolved</option>
                            </select>
                            <select value={priorityFilter} onChange={(e) => setPriorityFilter(e.target.value)}>
                                <option value="">All Priority</option>
                                <option value="High">High</option>
                                <option value="Medium">Medium</option>
                                <option value="Low">Low</option>
                            </select>
                            <select value={needFilter} onChange={(e) => setNeedFilter(e.target.value)}>
                                <option value="">All Needs</option>
                                <option value="Rescue">Rescue</option>
                                <option value="Food">Food</option>
                                <option value="Water">Water</option>
                                <option value="Medicine">Medicine</option>
                                <option value="Medical">Medical</option>
                            </select>
                            <select value={sortBy} onChange={(e) => setSortBy(e.target.value)}>
                                <option value="priority">Sort: Priority</option>
                                <option value="victims">Sort: Victims</option>
                                <option value="recent">Sort: Recent</option>
                            </select>
                        </div>

                        {loading && <p>Loading incidents...</p>}
                        {error && <p style={{ color: '#e63946' }}>{error}</p>}
                        {!loading && filteredIncidents.length === 0 && <p>No incidents match filters.</p>}

                        {filteredIncidents.map((incident) => (
                            <div
                                key={incident._id}
                                onClick={() => setSelectedIncident(incident)}
                                style={{
                                    border: '1px solid #cbd5e1',
                                    borderLeft: `6px solid ${priorityColor(incident.priority)}`,
                                    borderRadius: 8,
                                    padding: 10,
                                    marginBottom: 8,
                                    cursor: 'pointer',
                                }}
                            >
                                <div style={{ display: 'flex', justifyContent: 'space-between' }}>
                                    <strong>{incident.village || 'Unknown location'}</strong>
                                    <span style={{ fontSize: 12 }}>{incident.status}</span>
                                </div>
                                <div style={{ fontSize: 13, marginTop: 4 }}>
                                    Victims: {incident.estimatedVictims ?? '?'} • Confidence: {Math.round((incident.confidenceScore || 0) * 100)}%
                                </div>
                                <div style={{ fontSize: 12, opacity: 0.8 }}>
                                    Needs: {(incident.needs || []).join(', ')}
                                    {incident.assignedTeam ? ` • Assigned: ${incident.assignedTeam}` : ''}
                                </div>
                                </div>
                        ))}

                        <h3 style={{ marginTop: 18 }}>Resources by Facility</h3>
                        {Object.entries(groupedResources).map(([ownerType, list]) => {
                            const byFacility = list.reduce((acc, r) => {
                                const name = r.ownerId?.name || 'Unnamed Facility';
                                acc[name] = acc[name] || [];
                                acc[name].push(r);
                                return acc;
                            }, {});
                            return (
                                <div key={ownerType} style={{ marginBottom: 12 }}>
                                    <strong style={{ fontSize: 13 }}>{ownerType}s ({Object.keys(byFacility).length})</strong>
                                    {Object.entries(byFacility).map(([facilityName, items]) => (
                                        <div
                                            key={facilityName}
                                            style={{
                                                border: '1px solid #cbd5e1',
                                                borderRadius: 6,
                                                padding: '6px 8px',
                                                marginTop: 6,
                                                fontSize: 12,
                                            }}
                                        >
                                            <div style={{ fontWeight: 600, marginBottom: 4 }}>{facilityName}</div>
                                            <div style={{ display: 'flex', flexWrap: 'wrap', gap: 4 }}>
                                                {items.map((r) => (
                                                    <span
                                                        key={r._id}
                                                        style={{
                                                            padding: '2px 6px',
                                                            borderRadius: 4,
                                                            border: r.quantity <= 5 ? '1px solid #e63946' : '1px solid #cbd5e1',
                                                            color: r.quantity <= 5 ? '#e63946' : 'inherit',
                                                        }}
                                                    >
                                                        {r.resourceType}: {r.quantity} {r.unit || ''}
                                                    </span>
                                                ))}
                                            </div>
                                        </div>
                                    ))}
                                </div>
                            );
                        })}
                    </aside>

                    <main style={{ flex: 1, position: 'relative', minHeight: 450 }}>
                        <div style={{ position: 'absolute', top: 10, right: 10, zIndex: 1000, background: 'rgba(255,255,255,0.92)', color: '#111', padding: 10, borderRadius: 8, boxShadow: '0 2px 8px rgba(0,0,0,0.2)', fontSize: 12 }}>
                            <label style={{ display: 'block' }}><input type="checkbox" checked={showHeatmap} onChange={(e) => setShowHeatmap(e.target.checked)} /> Heatmap</label>
                            <label style={{ display: 'block' }}><input type="checkbox" checked={showFacilities} onChange={(e) => setShowFacilities(e.target.checked)} /> Camps &amp; Hospitals</label>
                            <label style={{ display: 'block' }}><input type="checkbox" checked={showVehicles} onChange={(e) => setShowVehicles(e.target.checked)} /> Boats / Vehicles</label>
                            <hr style={{ margin: '6px 0' }} />
                            <div><span style={{ color: '#e63946' }}>●</span> High &nbsp;<span style={{ color: '#f4a261' }}>●</span> Med &nbsp;<span style={{ color: '#2a9d8f' }}>●</span> Low</div>
                        </div>

                        <MapContainer center={[22.9868, 87.8550]} zoom={11} style={{ height: 'calc(100vh - 56px)', width: '100%' }}>
                            <TileLayer attribution="&copy; OpenStreetMap contributors" url="https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png" />
                            <FitBoundsHelper points={allPoints} />
                            <HeatmapLayer
                                enabled={showHeatmap}
                                points={validIncidents.map((i) => [i.location.lat, i.location.lng, i.estimatedVictims || 5])}
                            />
                            {validIncidents.map((i) => {
                                const radius = Math.min(20, Math.max(7, (i.estimatedVictims || 5) * 0.6));
                                return (
                                    <CircleMarker
                                        key={i._id}
                                        center={[i.location.lat, i.location.lng]}
                                        radius={radius}
                                        pathOptions={{ color: priorityColor(i.priority), fillColor: priorityColor(i.priority), fillOpacity: 0.7 }}
                                        eventHandlers={{ click: () => setSelectedIncident(i) }}
                                    >
                                        <Popup>
                                            <strong>{i.village || 'Incident'}</strong><br />
                                            Priority: {i.priority} • {i.status}<br />
                                            Victims: {i.estimatedVictims ?? '?'}
                                        </Popup>
                                    </CircleMarker>
                                );
                            })}
                            {showFacilities && validFacilities.map((f) => (
                                <Marker key={f._id} position={[f.location.lat, f.location.lng]} icon={facilityIcon(f.role)}>
                                    <Popup>
                                        <strong>{f.name}</strong> ({f.role})<br />
                                        {(f.resources || []).map((r) => `${r.resourceType}: ${r.quantity}`).join(', ') || 'No resources'}
                                    </Popup>
                                </Marker>
                            ))}
                            {showVehicles && validVehicles.map((v) => (
                                <Marker key={v._id} position={[v.location.lat, v.location.lng]} icon={vehicleIcon()}>
                                    <Popup>
                                        <strong>{v.label}</strong> ({v.vehicleType})<br />
                                        Updated: {v.updatedAt}
                                    </Popup>
                                </Marker>
                            ))}
                        </MapContainer>
                    </main>
                </div>
            )}

            <IncidentDrawer
                incident={selectedIncident}
                onClose={() => setSelectedIncident(null)}
                onStatusChange={handleStatusChange}
                onAssign={handleAssign}
            />
        </div>
    );
}
