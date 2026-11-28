import axios from 'axios';
import { API_BASE_URL } from '../config';

const api = axios.create({
  baseURL: API_BASE_URL,
  timeout: 15000,
});

function authHeaders(token) {
  return { headers: { Authorization: `Bearer ${token}` } };
}

export function getWsUrl() {
  try {
    const url = new URL(API_BASE_URL);
    const proto = url.protocol === 'https:' ? 'wss:' : 'ws:';
    return `${proto}//${url.host}/ws`;
  } catch {
    return 'wss://resqgrid-api.bibekgorai2002.workers.dev/ws';
  }
}

export async function login(phone, password) {
  const res = await api.post('/auth/login', { phone, password });
  return res.data;
}

export async function getIncidents(token, filters = {}) {
  const params = new URLSearchParams();
  if (filters.status) params.set('status', filters.status);
  if (filters.priority) params.set('priority', filters.priority);
  if (filters.need) params.set('need', filters.need);
  if (filters.village) params.set('village', filters.village);
  const qs = params.toString();
  const res = await api.get(`/incidents${qs ? `?${qs}` : ''}`, authHeaders(token));
  return res.data;
}

export async function updateIncidentStatus(token, id, status, note) {
  const res = await api.patch(`/incidents/${id}/status`, { status, note }, authHeaders(token));
  return res.data;
}

export async function assignIncident(token, id, assignedTeam) {
  const res = await api.post(`/incidents/${id}/assign`, { assignedTeam }, authHeaders(token));
  return res.data;
}

export async function getResources(token) {
  const res = await api.get('/resources', authHeaders(token));
  return res.data;
}

export async function getFacilities(token) {
  const res = await api.get('/camps-hospitals', authHeaders(token));
  return res.data;
}

export async function getVehicles(token) {
  const res = await api.get('/vehicles', authHeaders(token));
  return res.data;
}

export async function getAnalytics(token) {
  const res = await api.get('/analytics', authHeaders(token));
  return res.data;
}

export async function getKnowledge(token, filters = {}) {
  const params = new URLSearchParams();
  if (filters.village) params.set('village', filters.village);
  if (filters.category) params.set('category', filters.category);
  if (filters.search) params.set('search', filters.search);
  const qs = params.toString();
  const res = await api.get(`/knowledge${qs ? `?${qs}` : ''}`, authHeaders(token));
  return res.data;
}

export async function addKnowledge(token, payload) {
  const res = await api.post('/knowledge', payload, authHeaders(token));
  return res.data;
}

export async function updateKnowledge(token, id, payload) {
  const res = await api.put(`/knowledge/${id}`, payload, authHeaders(token));
  return res.data;
}

export async function getAdminUsers(token) {
  const res = await api.get('/admin/users', authHeaders(token));
  return res.data;
}

export async function createAdminUser(token, payload) {
  const res = await api.post('/admin/users', payload, authHeaders(token));
  return res.data;
}

export async function updateAdminUser(token, id, payload) {
  const res = await api.patch(`/admin/users/${id}`, payload, authHeaders(token));
  return res.data;
}
