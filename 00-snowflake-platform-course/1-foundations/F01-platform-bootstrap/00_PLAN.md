# F01: Platform Bootstrap

**Time:** 2 hrs | **Cost:** about 0.5-1 credit (mostly the one-time data seed) | **Depends on:** nothing

## Ticket
> FinCore Bank has signed. Before engineers start on Monday, stand up the platform skeleton: layered databases,
> warehouses per workload, a cost guardrail, and realistic source data to build on. Everything must be in a script
> so we can rebuild it in any account.

### Acceptance criteria
1. Databases `FINCORE_SRC`, `FINCORE_RAW`, `FINCORE_CORE`, `FINCORE_ANALYTICS`, `FINCORE_ADMIN` exist with the schemas below.
2. Four warehouses (`FC_LOAD_WH`, `FC_TRANSFORM_WH`, `FC_BI_WH`, `FC_ADMIN_WH`): XS, auto-suspend 60 s,
   auto-resume on, initially suspended, each with a comment saying what it's for.
3. `FC_BI_WH` is multi-cluster (min 1, max 3, STANDARD scaling).
4. Resource monitor `FC_MONTHLY_RM`: 50 credits a month, notify at 75%, suspend at 100%, suspend immediately at 110%,
   attached to all four warehouses (and **not** to the account).
5. Source data seeded: 200 branches, 1M customers, 1.5M accounts, 300k loans, 100M transactions.
6. `03_prove.sql` returns all `PASS`.

| Database | Schemas |
|---|---|
| FINCORE_SRC | CORE_BANKING |
| FINCORE_RAW | LANDING, CORE_BANKING, CRM, CARDS |
| FINCORE_CORE | BANKING, CARDS |
| FINCORE_ANALYTICS | REPORTING |
| FINCORE_ADMIN | OPS |

## Skip Test (25 minutes, no docs, no AI)
1. Write the DDL for criteria 1-4 from memory and run it.
2. Write a query that lists the top 5 warehouses by credits used yesterday, account-wide.
3. Write one query that lists every table dropped in the account in the last 7 days. Which schema has to be used, and why not `INFORMATION_SCHEMA`?
4. Write a query over `SHOW WAREHOUSES` output that lists every warehouse with auto-suspend over 5 minutes or with no resource monitor.

Pass = all 4 work, then run `90_fast_forward.sql` and `01b_seed_source.sql` (every later lesson needs the data). Answers: `solutions/`.

## Steps
1. [ ] Read the header of `01_lab.sql` and run sections 1-3 (warehouses, databases, resource monitor). Fill the `YOUR TURN` gaps.
2. [ ] Run `01b_seed_source.sql` (3-8 minutes). It creates a temporary MEDIUM warehouse and drops it at the end.
3. [ ] Run section 4 of `01_lab.sql`: explore the account with `SHOW`, `INFORMATION_SCHEMA` and `ACCOUNT_USAGE`.
4. [ ] Optional (30 min): set up Snowflake CLI (commands below) and run `03_prove.sql` from your terminal.
5. [ ] Run `02_break_fix.sql`, then find and fix every warehouse that breaks the standard.
6. [ ] Run `03_prove.sql`. All `PASS`.
7. [ ] Fill in `worksheet/platform_bootstrap_standard.md`.

### Snowflake CLI (optional step 4)
```bash
pip install snowflake-cli          # or: winget install snowflake.snowflake-cli
snow connection add                # name it: fincore. Use your account identifier, user, SSO or password
snow connection test -c fincore
snow sql -c fincore -f 00-snowflake-platform-course/1-foundations/F01-platform-bootstrap/03_prove.sql
```
You'll use the CLI again in P10 (CI/CD), so it's worth setting up now.

## Things to watch
- **`ACCOUNT_USAGE` is delayed** (45 minutes to 3 hours, depending on the view) but keeps a year of history,
  including dropped objects. `INFORMATION_SCHEMA` is real-time but covers one database and shorter history.
  Pick the right one in every monitoring query you write.
- **Never attach a lab resource monitor to the account** if this is a shared company account: it would suspend other teams' warehouses.
- **`INITIALLY_SUSPENDED = TRUE`**: without it, `CREATE WAREHOUSE` starts the warehouse and begins billing.
- **Seed size**: 100M transactions is deliberate. F02, F03 and F05 need a table big enough to show real effects.

## Stretch goals
- Rewrite sections 1-3 as a Snowflake Scripting block that loops over an array of warehouse names.
- Look up `CREATE OR ALTER WAREHOUSE`. When is it better than `CREATE ... IF NOT EXISTS` for a bootstrap script?

## Notes
(write what you learn here)
