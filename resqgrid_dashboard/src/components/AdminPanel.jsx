import { useState } from 'react';

const ROLES = ['Citizen', 'Volunteer', 'Hospital', 'NGO', 'Camp', 'RescueTeam', 'Admin'];

export default function AdminPanel({ users, onCreateUser, onUpdateUser }) {
    const [name, setName] = useState('');
    const [phone, setPhone] = useState('');
    const [password, setPassword] = useState('');
    const [role, setRole] = useState('Volunteer');

    async function handleCreate(e) {
        e.preventDefault();
        if (!name.trim() || !phone.trim() || password.length < 6) return;
        await onCreateUser({ name: name.trim(), phone: phone.trim(), password, role });
        setName('');
        setPhone('');
        setPassword('');
    }

    return (
        <div style={{ padding: 20, maxWidth: 1000, margin: '0 auto' }}>
            <h2>Admin — User Management</h2>

            <form onSubmit={handleCreate} style={{ display: 'flex', gap: 8, flexWrap: 'wrap', marginBottom: 20 }}>
                <input placeholder="Name" value={name} onChange={(e) => setName(e.target.value)} style={{ padding: 8 }} />
                <input placeholder="Phone" value={phone} onChange={(e) => setPhone(e.target.value)} style={{ padding: 8 }} />
                <input placeholder="Password" type="password" value={password} onChange={(e) => setPassword(e.target.value)} style={{ padding: 8 }} />
                <select value={role} onChange={(e) => setRole(e.target.value)} style={{ padding: 8 }}>
                    {ROLES.map((r) => <option key={r} value={r}>{r}</option>)}
                </select>
                <button type="submit" style={{ padding: '8px 14px' }}>Create User</button>
            </form>

            <table style={{ width: '100%', borderCollapse: 'collapse' }}>
                <thead>
                    <tr style={{ textAlign: 'left', borderBottom: '2px solid #cbd5e1' }}>
                        <th style={{ padding: 8 }}>Name</th>
                        <th style={{ padding: 8 }}>Phone</th>
                        <th style={{ padding: 8 }}>Role</th>
                        <th style={{ padding: 8 }}>Status</th>
                        <th style={{ padding: 8 }}>Actions</th>
                    </tr>
                </thead>
                <tbody>
                    {users.map((u) => (
                        <tr key={u._id} style={{ borderBottom: '1px solid #e2e8f0' }}>
                            <td style={{ padding: 8 }}>{u.name}</td>
                            <td style={{ padding: 8 }}>{u.phone}</td>
                            <td style={{ padding: 8 }}>
                                <select
                                    value={u.role}
                                    onChange={(e) => onUpdateUser(u._id, { role: e.target.value })}
                                >
                                    {ROLES.map((r) => <option key={r} value={r}>{r}</option>)}
                                </select>
                            </td>
                            <td style={{ padding: 8 }}>{u.isActive ? 'Active' : 'Disabled'}</td>
                            <td style={{ padding: 8 }}>
                                <button onClick={() => onUpdateUser(u._id, { isActive: !u.isActive })}>
                                    {u.isActive ? 'Disable' : 'Enable'}
                                </button>
                            </td>
                        </tr>
                    ))}
                </tbody>
            </table>
        </div>
    );
}
