# CADERF Simulation & Evaluation

## 1. Methodology
We evaluated **CADERF** (*Context-Aware Disaster Evidence Reconciliation Framework*) using `Backend_legacy/simulation/runSimulation.js` on **1,000 synthetic disaster reports** generated around **40 ground-truth disaster events**, comparing four aggregation strategies:
1. **Raw Reports** (no deduplication)
2. **Majority Vote** (fixed spatial clustering + majority label)
3. **Weighted Fusion** (source-weighted spatial clustering)
4. **CADERF** (adaptive per-need radius, 48-hour window, Dice text similarity, >50% victim-count conflict detection, confidence scoring)

## 2. Observed Results (`node Backend_legacy/simulation/runSimulation.js`)

| Method | Total Incidents | Avg Fragmentation | Contamination Rate (%) | Purity Rate (%) | Duplicate Reduction (%) | Processing Time (ms) |
|---|---:|---:|---:|---:|---:|---:|
| **Raw Reports** | 1000 | 19.85 | 0.0% | 100.0% | 0.0% | 1 |
| **Majority Vote** | 202 | 1.13 | 4.5% | 73.2% | 79.8% | 6 |
| **Weighted Fusion** | 202 | 1.13 | 4.5% | 73.2% | 79.8% | 4 |
| **CADERF** | **235** | **1.30** | **1.7%** | **88.9%** | **76.5%** | **64** |

## 3. Interpretation (Precision-over-Recall Trade-off)
- **Contamination dropped from 4.5% to 1.7%** (a **62.2% reduction** in mis-merged unrelated emergencies) compared to Majority Vote and Weighted Fusion.
- **Cluster Purity rose from 73.2% to 88.9%** (+15.7 percentage points).
- **Duplicate Reduction remained high at 76.5%** (1,000 raw reports condensed into 235 actionable incidents), with slightly higher fragmentation (1.30 vs 1.13) — an intentional **precision-over-recall trade-off** so two distinct nearby emergencies (e.g., Medical vs Food within 150–500 m) are never erroneously merged into one.
- **Runtime:** 64 ms for 1,000 reports (<0.07 ms/report), suitable for serverless edge execution on Cloudflare Workers.
