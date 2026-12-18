# ResQGrid Live Demo Script (~10 Minutes)

## Scene 1 — Citizen SOS (Online) & CADERF Deduplication (3 min)
1. Open **Government Dashboard** (`Admin`: `9000000007` / `password123`) on laptop/projector. Point out the clean map & CADERF noise reduction widget.
2. On **Phone A (ResQGrid Citizen App)**, log in as `9000000001` / `password123`.
3. Tap **Rescue** → enter `"20 people stranded on school roof near Ghatal"`, victims `20`, tap **Submit SOS**.
4. Show the new **High** priority incident appear live on the Dashboard map and in **My Reports**.
5. On **Phone B (ResQGrid Volunteer App)**, log in as `9000000002` / `password123`, submit a confirming field report (`20` victims) at the same location.
6. **Point out on Dashboard:** Still **ONE** incident (not two!), confidence score increased, timeline shows 2 entries.

## Scene 2 — Conflicting Evidence Handling (2 min)
1. On **Phone A** (or second citizen `9000000008`), submit a conflicting report at the same spot: `"Only 5 people on roof"`, victims `5`.
2. Open the **Incident Drawer** on the Dashboard:
   - Still **ONE** incident (no duplicate incident spawned).
   - Report 3 is marked **`Conflicting`**.
   - Confidence score dropped (`× 0.7`) with a conflict warning banner.
   - `estimatedVictims` remains **`20`** (conservative safety-first rule).
   - Timeline shows all 3 events.

## Scene 3 — Offline Relay & Local Knowledge (2.5 min)
1. Turn **OFF** Wi-Fi & Mobile Data on **Phone A**. Submit a **Water** SOS.
2. Show `Relayed to nearby responder` (or `Saved offline` in **Pending Queue**).
3. On **Phone B (Volunteer)**, show **Knowledge** tab (permanent bridge/shelter/danger-zone records with history), and **Camps & Map** tab.

## Scene 4 — Multi-Role Coordination & Analytics (2.5 min)
1. Show **Hospital** (`9000000003`) updating Beds/Oxygen, or **Camp** (`9000000006`) capacity warning.
2. On **Dashboard**, assign the Rescue incident to RescueTeam, change status to `InProgress`, and open the **Analytics** tab to show duplicate reduction %, confidence, and resource overview.
