# ResQGrid — Offline-First Disaster Response & Evidence Reconciliation System

ResQGrid is an offline-first disaster response platform (MCA academic/research project, LPU) built around **CADERF** (*Context-Aware Disaster Evidence Reconciliation Framework*). Citizens send SOS reports even without cellular internet via phone-to-phone Google Nearby Connections or an ESP32 SoftAP offline node; CADERF merges duplicate, supporting, and conflicting reports into **one clean Incident** with a confidence score and timeline so responders never drown in raw duplicate messages.

---

## Architecture

```mermaid
flowchart LR
  C["Citizen App (Flutter)"] -->|Internet| W["Cloudflare Worker (Hono + CADERF)"]
  C -->|No Internet: Nearby Connections| V["Volunteer App (Flutter)"]
  C -->|No Internet: Wi-Fi SoftAP| E["ESP32 Offline Node (LittleFS)"]
  E -->|Volunteer Pickup| V
  V -->|Internet| W
  W <-->|SQLite| D1[("Cloudflare D1")]
  W <-->|WebSocket| DO["Durable Object RealtimeHub"]
  DO -->|Live Events| GD["Government Dashboard (React + Leaflet)"]
  W <-->|REST API| GD
```

---

## Repository Layout (Exactly 3 Client Apps + Backend)

| Path | Description |
|---|---|
| `resqgrid_citizen_app/` | **Citizen App** (Flutter) — SOS form, 1-tap SOS, GPS, photo, Nearby relay, offline queue, facilities map, local knowledge |
| `resqgrid_resq_app/` | **ResQGrid Volunteer App** (Flutter) — Role-based dashboards (Volunteer, Hospital, NGO, Camp, RescueTeam) + Nearby relay + ESP32 pull |
| `resqgrid_dashboard/` | **Government Dashboard** (React + Vite + Leaflet) — Live map, heatmap, CADERF incident drawer, analytics, knowledge, admin |
| `packages/resqgrid_core/` | Shared Flutter package (`CommService`, `RelayService`, `LocalQueueService`, `SessionService`, theme helpers) |
| `cloudflare/worker/` | Cloudflare Worker API (Hono + D1 + Web Crypto PBKDF2/JWT + CADERF + Durable Object WebSocket hub) |
| `migrations/` | Versioned D1 SQL migrations (`0001_init.sql`, `0002_indexes_and_extensions.sql`) |
| `esp32_offline_node/` | ESP32 SoftAP + LittleFS captive-portal SOS node (Arduino `.ino` + PlatformIO) |
| `Backend_legacy/` | Original Node/Express/Mongoose reference + `simulation/runSimulation.js` |
| `scripts/` | `e2e-caderf.mjs` E2E verification script |
| `files/` | API reference, test report, evaluation, demo script, paper draft, slides outline, phase-wise PDFs |

---

## Seed Accounts (Dummy Demo Credentials)

All seed accounts use password **`password123`**:

| Role | Phone | Notes |
|---|---|---|
| Citizen | `9000000001` | Primary citizen demo account |
| Citizen | `9000000008` | Secondary citizen (for conflict demo) |
| Volunteer | `9000000002` | Volunteer dashboard + Nearby relay + ESP32 |
| Volunteer | `9000000010` | Secondary volunteer |
| Hospital | `9000000003` | Hospital resource dashboard (6 fields) |
| RescueTeam | `9000000004` | Rescue Team mobile dashboard + Dashboard login |
| NGO | `9000000005` | NGO inventory dashboard |
| Camp | `9000000006` | Relief Camp capacity/supplies dashboard |
| Admin | `9000000007` | Government Dashboard + Admin user management |

---

## Quick Setup & Run

### 1. Backend (Cloudflare Worker + D1)
```powershell
cd cloudflare/worker
npm install
npm test                    # Runs 14 Vitest unit & integration tests against D1 SQLite mock
npx wrangler login          # Authenticate Cloudflare account
npx wrangler deploy         # Deploy Worker + Durable Object
```

### 2. Government Dashboard (React + Vite)
```powershell
cd resqgrid_dashboard
npm install
npm run lint
npm run build
npm run dev                 # Local dev server at http://localhost:5173
```

### 3. Flutter Apps (Citizen & Volunteer)
```powershell
cd resqgrid_citizen_app
flutter pub get
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --release

cd ../resqgrid_resq_app
flutter pub get
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --release
```

### 4. E2E & CADERF Simulation
```powershell
node scripts/e2e-caderf.mjs
node Backend_legacy/simulation/runSimulation.js
```

---

## Troubleshooting
- **401 Unauthorized in Dashboard/Apps:** Ensure Worker is deployed and `AppConfig.baseUrl` / `API_BASE_URL` points to your Worker `/api` URL.
- **Nearby Relay not discovering peers:** Both Android devices must have Bluetooth, Location, and Nearby/Wi-Fi permissions granted.
- **D1 auth error during `wrangler deploy`:** Run `npx wrangler login` and verify `database_id` in `cloudflare/worker/wrangler.jsonc`.
