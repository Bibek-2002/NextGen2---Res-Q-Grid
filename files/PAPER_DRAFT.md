# ResQGrid: Offline-First Disaster Evidence Reconciliation Using CADERF

**Authors:** Bibek Gorai et al. (MCA Research Project, Lovely Professional University)

## Abstract
During floods and cyclones, cellular networks fail and emergency control rooms are overwhelmed by duplicate, partial, and contradictory SOS messages. Aligning with the **Sendai Framework for Disaster Risk Reduction (Priority 1 & Priority 4)** and **India's NDMA guidelines** on last-mile community resilience, we present **ResQGrid**, an offline-first disaster-response architecture combining (1) delay-tolerant phone-to-phone relay (Google Nearby Connections) and ESP32 LittleFS SoftAP nodes, (2) permanent community local-knowledge preservation, and (3) **CADERF** (*Context-Aware Disaster Evidence Reconciliation Framework*) running on serverless edge infrastructure (Cloudflare Workers + D1). On 1,000 synthetic reports across 40 ground-truth events, CADERF achieves **88.9% purity** (vs. 73.2% naive fusion) and **1.7% contamination** (vs. 4.5%), reducing raw report volume by **76.5%** in 64 ms.

## 1. Introduction & Policy Alignment
- **Sendai Framework (2015–2030):** Emphasizes understanding disaster risk (local hazard/infrastructure knowledge) and enhancing disaster preparedness for effective response.
- **NDMA Guidelines:** Stress last-mile connectivity when telecom towers fail and multi-agency coordination (Citizens, Volunteers, Hospitals, NGOs, Relief Camps, Rescue Teams).

## 2. Four Research Gaps Addressed
1. **Infrastructure Dependency:** Existing SOS apps fail when cellular backhaul drops; ResQGrid uses 3-tier `CommService` (Direct → Nearby P2P Relay → Local Queue / ESP32 LittleFS node).
2. **Information Overload & Duplication:** Raw crowdsourced feeds flood responders; CADERF merges duplicates into one incident.
3. **Silent Conflict Overwriting:** Naive fusion overwrites victim counts or drops minority reports; CADERF flags `Conflicting` evidence (`confidence × 0.7`) without spawning new incidents or lowering `estimatedVictims`.
4. **Ephemeral Local Knowledge:** Vital village context (broken bridges, high-ground shelters) is lost between disasters; ResQGrid persists versioned `local_knowledge`.

## 3. Related Work *(Placeholders for Final Citation Pass)*
- `[1]` Delay-Tolerant Networking (DTN) for disaster relief *(cite relevant MANET/DTN disaster papers)*.
- `[2]` Crowdsourced crisis mapping (Ushahidi / Sahana Eden) *(cite comparative crisis informatics literature)*.
- `[3]` Truth discovery & multi-source conflict resolution *(cite weighted fusion / truth-finding baselines)*.

## 4. CADERF Formalization
- **Adaptive Spatial Radius $R(\tau)$:** Medical = 150 m, Rescue = 250 m, Medicine = 300 m, Water = 400 m, Food = 500 m; temporal window $\Delta T = 48\text{ h}$.
- **Relationship Classification:** Evaluates Haversine distance $d \le R(\tau)$, Dice token similarity on descriptions, and victim-count divergence ($|v_1 - v_2| / \max(v_1, v_2) > 0.50 \Rightarrow \text{Conflicting}$).
- **Safety-First Reconciliation:** Conflicts link to the existing incident, append to `timeline`, multiply confidence by `0.7`, and preserve `estimatedVictims`.

## 5. Experimental Evaluation
*(See `files/EVALUATION.md` for full table: 1,000 reports, 40 ground-truth events; CADERF 88.9% purity, 1.7% contamination, 76.5% duplicate reduction, 64 ms.)*

## 6. Conclusion & Future Work
ResQGrid demonstrates that deterministic, edge-executable evidence reconciliation paired with P2P/ESP32 offline relay can bridge last-mile disaster communication gaps. Future work includes physical multi-hop field trials and LoRa gateway integration.
