import { useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { login } from '../services/api';

export default function Login() {
    const [phone, setPhone] = useState('');
    const [password, setPassword] = useState('');
    const [error, setError] = useState(null);
    const [loading, setLoading] = useState(false);
    const navigate = useNavigate();

    async function handleLogin(e) {
        e.preventDefault();
        if (!phone.trim() || password.length < 6) {
            setError('Enter a valid phone and password (min 6 chars)');
            return;
        }
        setLoading(true);
        setError(null);
        try {
            const result = await login(phone.trim(), password);
            if (result.token && (result.user.role === 'Admin' || result.user.role === 'RescueTeam')) {
                localStorage.setItem('token', result.token);
                localStorage.setItem('userName', result.user.name);
                localStorage.setItem('userRole', result.user.role);
                navigate('/dashboard');
            } else if (result.token) {
                setError('This dashboard is only for Admin/RescueTeam roles');
            } else {
                setError(result.message || 'Login failed');
            }
        } catch (err) {
            setError(err?.response?.data?.message || 'Could not connect to server. Check VITE_API_BASE_URL.');
        } finally {
            setLoading(false);
        }
    }

    return (
        <div style={{ display: 'flex', justifyContent: 'center', alignItems: 'center', minHeight: '100vh', background: '#0f172a', color: '#f8fafc', padding: 16 }}>
            <form onSubmit={handleLogin} style={{ width: '100%', maxWidth: 360, background: '#1e293b', padding: 28, borderRadius: 12, boxShadow: '0 10px 30px rgba(0,0,0,0.4)' }}>
                <h2 style={{ marginTop: 0 }}>ResQGrid Government</h2>
                <p style={{ color: '#94a3b8', fontSize: 14, marginBottom: 20 }}>Command & Evidence Reconciliation Dashboard</p>
                <input
                    type="text"
                    placeholder="Phone (e.g. 9000000007)"
                    value={phone}
                    onChange={(e) => setPhone(e.target.value)}
                    style={{ width: '100%', padding: 10, marginBottom: 12, borderRadius: 6, border: '1px solid #334155', background: '#0f172a', color: '#fff', boxSizing: 'border-box' }}
                />
                <input
                    type="password"
                    placeholder="Password"
                    value={password}
                    onChange={(e) => setPassword(e.target.value)}
                    style={{ width: '100%', padding: 10, marginBottom: 14, borderRadius: 6, border: '1px solid #334155', background: '#0f172a', color: '#fff', boxSizing: 'border-box' }}
                />
                {error && <p style={{ color: '#f87171', fontSize: 13 }}>{error}</p>}
                <button
                    type="submit"
                    disabled={loading}
                    style={{ width: '100%', padding: 11, background: '#e63946', color: '#fff', border: 0, borderRadius: 6, fontWeight: 'bold', cursor: 'pointer' }}
                >
                    {loading ? 'Logging in...' : 'Login'}
                </button>
            </form>
        </div>
    );
}
