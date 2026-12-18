# ResQGrid Test Report

This report strictly separates **verified by automated test**, **verified by static/build check**, and **needs real hardware/device testing**.

## Automated & Build Checks

| Suite | Command | Result | Scope |
|---|---|---|---|
| Backend CADERF & API (Vitest) | `cd cloudflare/worker && npm test` | **PASS (14/14)** | 7 CADERF unit tests + 7 Hono API integration tests against `node:sqlite` D1Mock |
| E2E CADERF & RBAC (In-Process) | `node scripts/e2e-caderf.mjs` | **PASS** | All 7 role logins, Citizen 403 RBAC, 3-report CADERF conflict scenario, idempotency, PATCH status, analytics (in-process Worker + D1Mock) |
| E2E CADERF & RBAC (**Live Worker + D1**) | `node scripts/e2e-caderf.mjs --url https://resqgrid-api.bibekgorai2002.workers.dev` | **PASS** | Verified live against deployed Worker + Cloudflare D1 (`resqgrid-db`) after applying migrations `0001` & `0002` |
| CADERF Simulation | `node Backend_legacy/simulation/runSimulation.js` | **PASS** | 1000 synthetic reports, 40 ground-truth events across 4 methods |
| Shared Core (`resqgrid_core`) | `cd packages/resqgrid_core && flutter test --no-pub` | **PASS (5/5)** | `LocalQueueService` CRUD/dedup, `CommService` direct/relay/queue/flush with mocks, `priority_theme` |
| Citizen App Analyzer | `cd resqgrid_citizen_app && flutter analyze --no-pub` | **PASS (0 issues)** | Full static analysis |
| Citizen App Widget Tests | `cd resqgrid_citizen_app && flutter test --no-pub` | **PASS (3/3)** | `LoginScreen`, `SosFormScreen`, `ProfileScreen` |
| Volunteer App Analyzer | `cd resqgrid_resq_app && flutter analyze --no-pub` | **PASS (0 issues)** | Full static analysis |
| Volunteer App Widget Tests | `cd resqgrid_resq_app && flutter test --no-pub` | **PASS (4/4)** | `LoginScreen`, `HospitalDashboard`, `NgoDashboard`, `CampDashboard` |
| Government Dashboard | `cd resqgrid_dashboard && npm run lint && npm run build` | **PASS (0 errors)** | ESLint + Vite production bundle |

## Untested / Requires Physical Hardware or Live Cloud Auth

| Item | Status | Reason / How to Verify |
|---|---|---|
| Two-phone Nearby Connections relay | **UNTESTED on physical phones** | Requires two Android devices with Bluetooth & Location; see `files/MANUAL_DEVICE_TESTS.md` |
| ESP32 Offline Node firmware | **UNTESTED on physical ESP32** | Requires ESP32 DevKit + Arduino IDE or PlatformIO; see `files/MANUAL_DEVICE_TESTS.md` |
| Live Dashboard WebSocket E2E in browser | **UNTESTED against live Worker** | Verified in code; test after deploying Worker |
