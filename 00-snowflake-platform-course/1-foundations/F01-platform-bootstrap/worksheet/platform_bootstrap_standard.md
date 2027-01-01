# Worksheet: Platform Bootstrap Standard

Fill this in for FinCore, then keep it as your template for every new client account.

## 1. Layers
| Layer | Database | Purpose | Time Travel days | Who writes | Who reads |
|---|---|---|---|---|---|
| Raw | FINCORE_RAW | | | | |
| Core | FINCORE_CORE | | | | |
| Analytics | FINCORE_ANALYTICS | | | | |
| Admin | FINCORE_ADMIN | | | | |

Why database-per-layer and not schema-per-layer in one database? (2-3 sentences. You'll revisit this in A01.)

>

## 2. Warehouses
| Warehouse | Workload | Size | Auto-suspend | Multi-cluster | Why this size |
|---|---|---|---|---|---|
| FC_LOAD_WH | | | | | |
| FC_TRANSFORM_WH | | | | | |
| FC_BI_WH | | | | | |
| FC_ADMIN_WH | | | | | |

## 3. Naming standard
- Warehouses: `<CLIENT>_<WORKLOAD>_WH`
- Databases:
- Schemas:
- Stages / file formats:
- Roles: (complete after F08)

## 4. Warehouse rules (checked daily by the break/fix query)
- [ ] auto-suspend <= 60 s (exceptions need a written reason: )
- [ ] auto-resume on
- [ ] resource monitor attached
- [ ] comment states owner and workload
- [ ] created `INITIALLY_SUSPENDED`

## 5. Cost guardrails
| Monitor | Quota | Notify | Suspend | Suspend immediately | Attached to |
|---|---|---|---|---|---|
| FC_MONTHLY_RM | | | | | |

What does a resource monitor NOT cover, and what will you use for that? (answer after P06)

>

## 6. Monitoring source cheat sheet
| Question | Use | Why |
|---|---|---|
| What exists right now in one database? | | |
| What was dropped last week? | | |
| What ran in the last hour? | | |
| Credits per warehouse last month? | | |
