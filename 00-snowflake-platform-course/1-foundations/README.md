# Foundations (Week 1, about 20 hours)

You'll stand up the FinCore Bank platform and learn how Snowflake works inside by measuring it, not by reading about it.

## Start here: Day 1 diagnostic (about 3 hours)
Open [00-diagnostic/00_PLAN.md](00-diagnostic/00_PLAN.md). It walks you through every Foundations Skip Test in order and gives
you your personal route for the week.

## Lessons

| # | Folder | Ticket | Hrs | Depends on |
|---|---|---|---|---|
| F01 | [F01-platform-bootstrap](F01-platform-bootstrap/) | Stand up the FinCore platform skeleton and seed source data | 2 | — |
| F02 | [F02-warehouse-sizing](F02-warehouse-sizing/) | Size the warehouses: slow at 9am, expensive at night | 3 | F01 |
| F03 | [F03-pruning-micro-partitions](F03-pruning-micro-partitions/) | The transactions table scans everything | 2.5 | F01 |
| F04 | [F04-recovery-drills](F04-recovery-drills/) | DELETE without WHERE on prod: restore it, then give devs a copy | 2 | F03 |
| F05 | [F05-cache-proof](F05-cache-proof/) | Prove which cache answered each query | 1.5 | F03 |
| F06 | [F06-file-loading](F06-file-loading/) | Load daily CSV, JSON and Parquet files; bad rows must not stop the load | 3 | F01 |
| F07 | [F07-semi-structured-json](F07-semi-structured-json/) | Make nested card-event JSON queryable | 2 | F06 |
| F08 | [F08-rbac-model](F08-rbac-model/) | Set up access for analysts, engineers, auditors and a service user | 4 | F01-F07 |

## The 6 steps in every lesson
Full guide, with what each file is for: [../HOW_TO_USE.md](../HOW_TO_USE.md). Each lab is also available as a
notebook (`01_lab.ipynb`): same content, use either one.

The file numbers follow these steps. Skip `90_fast_forward.sql` unless you passed the Skip Test. F06 and F07 also have a
`00_source_drop.sql` to run before the lab. In F01, run `01b_seed_source.sql` after section 3 of the lab.

1. **Ticket**: read `00_PLAN.md`: the task and its acceptance criteria.
2. **Skip Test**: timed, no docs or AI. Pass all = run `90_fast_forward.sql`, do the lesson worksheet, move on.
3. **Build**: run `01_lab.sql` top to bottom. Fill every `-- YOUR TURN` gap.
4. **Break and fix**: run `02_break_fix.sql`. Something is now wrong. Find and fix it.
5. **Prove**: run `03_prove.sql`. Every row must say `PASS`.
6. **Worksheet**: fill in `worksheet/*.md`. This is what you reuse with clients.

Stuck for more than 15 minutes on a `YOUR TURN`? Look in `solutions/`, then write down in the Notes section of
`00_PLAN.md` what you missed. That note is the real lesson.

## Conventions used by every lab

| Thing | Name |
|---|---|
| Simulated source systems (pretend you can't query these in real life) | `FINCORE_SRC` |
| Landing + raw layer | `FINCORE_RAW` |
| Cleaned, conformed layer | `FINCORE_CORE` |
| Consumption layer (BI, data products) | `FINCORE_ANALYTICS` |
| Platform admin (control tables, monitoring, baselines) | `FINCORE_ADMIN` |
| Warehouses | `FC_LOAD_WH`, `FC_TRANSFORM_WH`, `FC_BI_WH`, `FC_ADMIN_WH` (all XS, 60 s auto-suspend) |
| Resource monitor | `FC_MONTHLY_RM` (on the FC_ warehouses only, never on the whole account) |

**Roles:** F01-F07 run as `SYSADMIN`, with `ACCOUNTADMIN` only where a script says so. F08 builds the proper role
model, and from the Practitioner stage onwards labs run as the F08 functional roles.

**Prerequisites:** Enterprise edition, a user that can use `ACCOUNTADMIN` and `SYSADMIN`, Snowsight. F02 also needs
Python 3.9+ with `snowflake-connector-python`. F08 needs `openssl` (Git Bash has it).

## Cost (whole week)
About **6-10 credits** if you do every lesson once. The two big items are seeding 100M transactions in F01
(a temporary MEDIUM warehouse, about 0.5 credits) and the sizing experiments in F02 (about 2 credits).
`FC_MONTHLY_RM` suspends the FC_ warehouses at 50 credits a month.

## End of week
Run `99_cleanup_foundations.sql` **only** if you are stopping the playbook. The Practitioner stage builds on everything here.
