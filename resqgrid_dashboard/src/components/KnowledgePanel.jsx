import { useState } from 'react';

const CATEGORIES = [
    'Road', 'Bridge', 'Shelter', 'BoatLaunchPoint', 'WaterDepth',
    'VillageContact', 'LocalLanguage', 'MedicalResource', 'LivestockArea', 'DangerZone',
];

export default function KnowledgePanel({ entries, onAdd, onUpdate, onFilter }) {
    const [search, setSearch] = useState('');
    const [category, setCategory] = useState('');
    const [newVillage, setNewVillage] = useState('');
    const [newCategory, setNewCategory] = useState('Road');
    const [newDesc, setNewDesc] = useState('');
    const [editingId, setEditingId] = useState(null);
    const [editDesc, setEditDesc] = useState('');

    async function handleCreate(e) {
        e.preventDefault();
        if (!newDesc.trim()) return;
        await onAdd({ category: newCategory, village: newVillage.trim() || null, description: newDesc.trim() });
        setNewDesc('');
    }

    async function handleSaveEdit(id) {
        if (!editDesc.trim()) return;
        await onUpdate(id, { description: editDesc.trim() });
        setEditingId(null);
        setEditDesc('');
    }

    return (
        <div style={{ padding: 20, maxWidth: 1000, margin: '0 auto' }}>
            <h2>Persistent Local Knowledge (Update-Only)</h2>

            <form onSubmit={handleCreate} style={{ display: 'flex', gap: 8, flexWrap: 'wrap', marginBottom: 16 }}>
                <select value={newCategory} onChange={(e) => setNewCategory(e.target.value)} style={{ padding: 8 }}>
                    {CATEGORIES.map((c) => <option key={c} value={c}>{c}</option>)}
                </select>
                <input
                    type="text"
                    placeholder="Village (e.g. Balarampur)"
                    value={newVillage}
                    onChange={(e) => setNewVillage(e.target.value)}
                    style={{ padding: 8 }}
                />
                <input
                    type="text"
                    placeholder="Description..."
                    value={newDesc}
                    onChange={(e) => setNewDesc(e.target.value)}
                    style={{ flex: 1, minWidth: 220, padding: 8 }}
                />
                <button type="submit" style={{ padding: '8px 14px' }}>Add / Upsert</button>
            </form>

            <div style={{ display: 'flex', gap: 8, marginBottom: 16 }}>
                <input
                    type="text"
                    placeholder="Search village or description..."
                    value={search}
                    onChange={(e) => setSearch(e.target.value)}
                    style={{ flex: 1, padding: 8 }}
                />
                <select value={category} onChange={(e) => setCategory(e.target.value)} style={{ padding: 8 }}>
                    <option value="">All categories</option>
                    {CATEGORIES.map((c) => <option key={c} value={c}>{c}</option>)}
                </select>
                <button onClick={() => onFilter({ search, category })}>Filter</button>
            </div>

            {entries.length === 0 ? (
                <p>No local knowledge entries found.</p>
            ) : (
                entries.map((entry) => (
                    <div key={entry._id} style={{ border: '1px solid #cbd5e1', borderRadius: 8, padding: 12, marginBottom: 10 }}>
                        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                            <strong>{entry.category} {entry.village ? `— ${entry.village}` : ''}</strong>
                            <button
                                onClick={() => {
                                    setEditingId(entry._id);
                                    setEditDesc(entry.description);
                                }}
                            >
                                Edit
                            </button>
                        </div>
                        {editingId === entry._id ? (
                            <div style={{ display: 'flex', gap: 8, marginTop: 8 }}>
                                <input value={editDesc} onChange={(e) => setEditDesc(e.target.value)} style={{ flex: 1, padding: 6 }} />
                                <button onClick={() => handleSaveEdit(entry._id)}>Save</button>
                                <button onClick={() => setEditingId(null)}>Cancel</button>
                            </div>
                        ) : (
                            <p style={{ margin: '6px 0 0' }}>{entry.description}</p>
                        )}
                        <div style={{ fontSize: 11, opacity: 0.7, marginTop: 4 }}>
                            Last updated: {entry.lastUpdated || entry.updatedAt} • History revisions: {(entry.history || []).length}
                        </div>
                    </div>
                ))
            )}
        </div>
    );
}
