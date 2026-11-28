# ResQGrid API Reference

Base URL: `https://resqgrid-api.bibekgorai2002.workers.dev/api` (or `http://localhost:8787/api` in `wrangler dev`).
Authenticated endpoints require `Authorization: Bearer <jwt>`.

---

## Health & Setup
- `GET /health` or `GET /api/health` → `200 OK` `{ "server": "ok", "database": "d1-connected" }`
- `POST /api/setup` → Idempotently initializes schema & seeds demo users/incidents/resources/knowledge.
- `GET /ws` → WebSocket upgrade routed to Durable Object `RealtimeHub` (broadcasts `incident-updated`, `vehicle-updated`).

## Authentication
- `POST /api/auth/register` — `{ name, phone, password, role? }` (`Citizen` by default). Returns `201 { token, user }`.
- `POST /api/auth/login` — `{ phone, password }` (rate-limited). Returns `200 { token, user }` (never includes `password`).

## SOS & Evidence Reports
- `POST /api/sos` (Authenticated)
  - Body: `{ location: { lat, lng }, evidenceType, description, victimCount?, clientId?, relayedBy?, capturedAt?, photo?/mediaURL? }`
  - `evidenceType`: `Rescue | Food | Water | Medicine | Medical`
  - Idempotent on `clientId`: duplicate `clientId` returns `200 { duplicateClientId: true, report, incident }`.
  - Runs CADERF reconciliation (`Duplicate`, `Supports`, `Conflicting`, or new `Incident`).
- `GET /api/sos/my-reports` (Authenticated) → Returns caller's submitted reports with linked incident summary.

## Incidents (CADERF Output)
- `GET /api/incidents?status=&priority=&need=&village=` (Roles: `Volunteer, RescueTeam, Admin`)
- `GET /api/incidents/:id` (Roles: `Volunteer, RescueTeam, Admin`) → Returns incident + populated `relatedReports` + `timeline`.
- `PATCH /api/incidents/:id/status` (Roles: `RescueTeam, Admin`) — `{ status: "Open|InProgress|Resolved", note? }`
- `POST /api/incidents/:id/assign` (Roles: `RescueTeam, Admin`) — `{ assignedTo?, assignedTeam? }`

## Local Knowledge (Permanent, Never Deleted)
- `GET /api/knowledge?village=&category=&search=` (Authenticated)
- `POST /api/knowledge` (Authenticated) — `{ category, description, location?, village?, mediaURL? }`
- `PUT /api/knowledge/:id` (Authenticated) — Updates entry and appends previous version to `history`.
- `POST /api/volunteer-update` (Role: `Volunteer`) — `{ category, description, location?, village? }`

## Resources, Facilities & Vehicles
- `GET /api/resources/me` (Authenticated) — Caller's own resource rows.
- `PUT /api/resources/me` (Authenticated) — Bulk upsert `[{ resourceType, quantity, unit }]`.
- `POST /api/hospital-update` (`Hospital`), `POST /api/ngo-inventory` (`NGO`), `POST /api/camp-status` (`Camp`).
- `GET /api/resources` (Authenticated) — All resource inventory rows.
- `GET /api/camps-hospitals` / `GET /api/facilities` (Authenticated) — Facilities with coordinates & resources.
- `POST /api/vehicles/location` (`Volunteer, RescueTeam, Admin`) — `{ location: { lat, lng }, label?, vehicleType?, active? }`
- `GET /api/vehicles` (Authenticated) — Active vehicles/boats.

## Analytics & Admin
- `GET /api/analytics` (`Volunteer, RescueTeam, Admin`) → `{ rawReportsCount, totalIncidents, duplicateReductionPct, avgConfidence, byStatus, byPriority, byNeed, perHour }`
- `GET /api/admin/users`, `POST /api/admin/users`, `PATCH /api/admin/users/:id` (`Admin` only).
