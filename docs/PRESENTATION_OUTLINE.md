# ResQGrid — Presentation Outline (12 Slides)

1. **Title & Motivation:** ResQGrid — Offline-First Disaster Response & CADERF (MCA, LPU).
2. **Problem Statement:** Telecom blackouts + 100s of duplicate/conflicting SOS messages paralyze rescue teams (Sendai & NDMA context).
3. **4 Research Gaps:** Cellular dependency, duplicate overload, naive conflict overwriting, loss of village knowledge.
4. **System Architecture:** 3 client apps (Citizen, Volunteer, Gov Dashboard) + Cloudflare Worker/D1 + Durable Object WebSockets + ESP32 SoftAP.
5. **Offline-First 3-Tier Delivery (`CommService`):** Internet → Google Nearby Connections P2P → Local Queue / ESP32 LittleFS.
6. **CADERF Engine:** Adaptive per-need radius (150–500 m), 48h window, Dice similarity, >50% victim conflict rule.
7. **Conflict Handling Walk-through:** 20 victims → Volunteer confirms 20 → Citizen says 5 → 1 incident, `Conflicting` tag, confidence ×0.7, victims stay 20.
8. **Citizen & Volunteer Apps:** Screenshots/walk-through of 5-need grid, 1-tap SOS, 5 responder roles, permanent local knowledge.
9. **Government Dashboard:** Live Leaflet map, heatmap, incident drawer, analytics, admin RBAC.
10. **Simulation Evaluation:** 1,000 reports — CADERF 88.9% purity (vs 73.2% naive), 1.7% contamination (vs 4.5%), 76.5% reduction in 64 ms.
11. **Verification & Testing Matrix:** 14 backend Vitest, 12 Flutter unit/widget tests, E2E script, Dashboard lint/build (honest separation of hardware tests).
12. **Conclusion & Future Scope:** Live demo, LoRa/ESP32 field trials, Q&A.
