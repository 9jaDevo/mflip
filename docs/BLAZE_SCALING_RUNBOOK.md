# Firebase scaling runbook

## Planning model

Use Firestore Standard and request-based Cloud Run in Iowa (us-central1) for this estimate. The existing Node HTTP handler is the deployment unit. Count one invocation for each HTTP request or scheduled worker run. Keep the database and workers in the same region. Validate latency and data residency for intended launch markets before selecting a region. Phase 12 does not deploy this topology.

Assume a 30-day month, DAU at 25% of MAU, two sessions per active day and 15 sessions per MAU per month. An active player averages 100 KiB of retained data including index overhead. Budget 22 KiB of external traffic per session including API calls and compressed sponsor assets. Cold recovery, cache misses, retries, write amplification and older histories raise these figures. Reconcile them to grouped billing export data and p95 usage after isolated load testing.

| Work per session | Reads | Writes | Invocations |
|---|---:|---:|---:|
| Campaign resume and incremental sync, including retry allowance and index reads | 7 | 3 | 1.40 |
| Referral lookup and occasional trusted qualification | 1 | 0.2 | 0.10 |
| Ranked Daily verification and league run writes | 4 | 1.5 | 0.25 |
| Bounded leaderboard and profile snapshots | 8 | 0 | 0.40 |
| Sponsor metadata leases, artwork cache misses and consented aggregate counters | 1.5 | 0.6 | 0.85 |
| Other account/operational calls | 1 | 0.3 | 0.20 |
| Total | 22.5 | 5.6 | 3.20 |

Rollup allowance each month is 44 jobs or invocations, 3,000 reads, 200 writes and 1,000 deletes. Add four deletes per MAU for expired operational records. Bounded rollups read up to 50 global entries and limited candidate queries, then write awards and an archive once per closed period. The 30-player cohorts use the existing course of play and promotion reads. Run expiry cleanup with a cursor or a bounded retry to finish backlogs. Declared TTL fields require a separately approved policy and incur billable deletes.

Assume 120 ms of billable work per invocation, one vCPU and 0.5 GiB, no minimum instances. Use gross Firestore rates of $0.03/$0.09/$0.01 per 100,000 reads/writes/deletes and approximately $0.15 per GiB-month retained. Cloud Run request rates are $0.40 per million, $0.000024 per active vCPU-second and $0.0000025 per GiB-second. Use $0.12/GiB as a planning egress allowance and verify the actual Cloud Run destination SKU. The table excludes free quotas and credits and is rounded. It excludes separate hosting/CDN, Auth tier charges where applicable, third-party services, retries beyond the model, taxes, backup/PITR, staging, store/provider fees and unusually large history cold sync. [Firestore regional pricing](https://cloud.google.com/firestore/pricing) · [Cloud Run regional pricing](https://cloud.google.com/run/pricing)

| MAU | DAU | Sessions | Reads | Writes | Deletes | Invocations | Storage GiB | Egress GiB | Estimated monthly USD |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 10,000 | 2,500 | 150,000 | 3,378,000 | 840,200 | 41,000 | 480,044 | 0.95 | 3.15 | $3.94 |
| 100,000 | 25,000 | 1,500,000 | 33,753,000 | 8,400,200 | 401,000 | 4,800,044 | 9.54 | 31.47 | $39.40 |
| 1,000,000 | 250,000 | 15,000,000 | 337,503,000 | 84,000,200 | 4,001,000 | 48,000,044 | 95.37 | 314.71 | $393.96 |

These are projections. The regression and emulator tests establish correctness on bounded fixtures. They do not establish production capacity at one million users.

## Cost controls

1. Require written rollout and billing authorization. Preserve isolated demo projects for regression. Configure actual and forecast alerts at 50%, 80% and 100% with an owner and on-call contact. Alert-only budgets are notifications and do not stop usage. [Google Cloud Budget alerts](https://cloud.google.com/billing/docs/how-to/budgets)
2. Split dashboard inbound requests by operation. Track cache hit rate, request and document volumes, transaction retries, p95 and p99 latency, error rate, TTL backlog and downloaded bytes. Separate cost labels for QA, sponsor, competition and campaign services.
3. Start with bounded requests, explicit instance and concurrency quotas, signed provider verification and no perpetual listeners. Tune quotas with measured deployment capacity and allow local play under backpressure. Keep max campaign batch size at 32 chapters and authenticated score queries at 50 rows. Ads stay ambient and independent of the FSM.
4. Enforce per-account reservations and retry windows. Add managed ingress throttles for public asset, authentication and webhook routes before external exposure. Rate-limit by operation and verified actor, cap queue and payload sizes, deduplicate trusted events, and reject direct wallet and moderation writes. Avoid retry unboundedness.
5. On anomaly, disable placement delivery and expensive optional HTTP routes first. Preserve wallet settlement and verified state. Confirm that the control document and short client lease are respected. Export evidence, investigate read amplification or hot documents, and adjust proposals before reopening traffic.
6. Keep a migration rollback plan. Retain legacy campaign records and the write barrier. Test deployment indexes and rules in a disposable project, and verify restore before enabling automated cleanup. Do not enable a new Cloud Billing plan, live budget or paid instance for this phase.
