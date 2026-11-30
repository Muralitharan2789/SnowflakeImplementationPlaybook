# 01 · Metadata-Driven Data Quality with Snowflake DMFs

Manage Snowflake **Data Metric Functions (DMFs)** from a single control table instead of one
`ALTER TABLE` script per rule. **One row = one data quality rule.** To add a rule, insert a row. The
procedures stay the same.

> Based on [Stop Writing Data Quality Scripts, Start Writing Metadata](https://cloudyard.in/2026/11/stop-writing-data-quality-scripts-start-writing-metadata/)
> by Sachin Mittal, with fixes for error handling, SQL safety and NULL results (see [What we changed](#what-we-changed-from-the-article)).

![Metadata-driven DQ](linkedin/metadata-driven-dq.gif)

## The problem

```sql
ALTER TABLE CUSTOMER ADD DATA METRIC FUNCTION SNOWFLAKE.CORE.NULL_COUNT ON (C_PHONE);
```

100 tables × 5 checks = **500 statements** to write and maintain, with no central record of which
rules exist, which ran, or which failed.

## Architecture

```
DMF_METADATA (rules) ──read by──> APPLY_PENDING_DMFS ──attaches DMFs to──> tables
        │
        └────────────read by──> RUN_DMFS_MANUALLY ──writes──> DATA_QUALITY_AUDIT_LOG (every result)
                                                              DATA_QUALITY_ALERTS    (violations only)
                                                                      │
                                                              VW_DQ_LATEST (PASS / ISSUE / NOT_RUN)
```

| Layer | Object | Purpose |
|---|---|---|
| Configuration | `DMF_METADATA` | One row per rule: table, column, DMF, schedule, args, flags |
| Attachment | `APPLY_PENDING_DMFS()` | Attaches only pending rules (idempotent) and sets one schedule per table |
| Execution | `RUN_DMFS_MANUALLY()` | Measures every active, attached rule on demand |
| Monitoring | `DATA_QUALITY_AUDIT_LOG`, `DATA_QUALITY_ALERTS`, `VW_DQ_LATEST` | Full history, actionable alerts, current status |

## What you'll learn

- Built-in DMFs (`SNOWFLAKE.CORE.NULL_COUNT`, `DUPLICATE_COUNT`, `ACCEPTED_VALUES`) vs custom DMFs
- Attaching DMFs with `ALTER TABLE ... ADD DATA METRIC FUNCTION ... ON (col)`
- `DATA_METRIC_SCHEDULE`: one schedule per table, shared by all its DMFs
- Verifying attachments with `INFORMATION_SCHEMA.DATA_METRIC_FUNCTION_REFERENCES`
- `SYSTEM$DATA_METRIC_SCAN` for DMFs that take arguments (`ACCEPTED_VALUES`)
- JavaScript stored procedures with `EXECUTE AS CALLER`, bind variables and identifier validation
- Designing an audit log (every result) separately from an alerts table (violations only)

## Prerequisites

- Snowflake **Enterprise edition or higher** (required for DMFs)
- A role that can create a database and alter tables (the lesson was run as `ACCOUNTADMIN`)
- A warehouse
- The `SNOWFLAKE_SAMPLE_DATA` share (present in most accounts)

## Files

| File | What it does |
|---|---|
| [`01_setup_and_run.sql`](01_setup_and_run.sql) | Full walkthrough, Steps 1–7, with comments on every statement |
| [`99_cleanup.sql`](99_cleanup.sql) | Detaches the DMFs and drops everything, including `DMF_DB` |
| [`linkedin/`](linkedin/) | Post text and visuals |

## Quick start

Run `01_setup_and_run.sql` from top to bottom, one section at a time:

1. **Sandbox**: creates `DMF_DB` and copies 1,000 rows each of `CUSTOMER` and `ORDERS`
2. **Custom DMFs**: `CHECK_HIGH_ACCTBAL`, `CHECK_NEGATIVE_TOTALPRICE`
3. **Control table**: registers 4 rules and runs the duplicate `RULE_NAME` guard
4. **Attach**: `CALL APPLY_PENDING_DMFS();`, then verifies with `DATA_METRIC_FUNCTION_REFERENCES`
5. **Result tables**: creates the audit log and the alerts table
6. **Measure**: `CALL RUN_DMFS_MANUALLY();`
7. **Status**: `SELECT * FROM VW_DQ_LATEST;`

Then add a new rule with **only an INSERT** (Step 7 of the script):

```sql
INSERT INTO DMF_METADATA (RULE_NAME, TABLE_NAME, COLUMN_NAME, DMF_NAME, DMF_TYPE, DMF_SCHEDULE)
VALUES ('Name Dupes', 'CUSTOMER', 'C_NAME', 'DUPLICATE_COUNT', 'BUILT-IN', 'USING CRON 0 1 1 1 * UTC');
CALL APPLY_PENDING_DMFS();
CALL RUN_DMFS_MANUALLY();
```

## Results (first run)

| TABLE_NAME | RULE_NAME | METRIC_COUNT | QUALITY_STATUS |
|---|---|---|---|
| CUSTOMER | Phone Nulls | 0 | PASS |
| CUSTOMER | High Acct Balance | 109 | ISSUE |
| ORDERS | Negative Price | 0 | PASS |
| CUSTOMER | Valid Segment Code | 0 | PASS |

All 4 rules are logged in the audit log, and only the one rule that found problems appears in the
alerts table. These counts come from the 1,000-row sample, so your numbers may differ.

## Two execution paths

```sql
-- Path A: direct invocation (custom DMFs and most built-ins)
SELECT DMF_DB.PUBLIC.CHECK_NEGATIVE_TOTALPRICE(SELECT O_TOTALPRICE FROM DMF_DB.PUBLIC.ORDERS);

-- Path B: ACCEPTED_VALUES via data metric scan
SELECT COUNT(*) FROM TABLE(SYSTEM$DATA_METRIC_SCAN(
  REF_ENTITY_NAME     => 'DMF_DB.PUBLIC.CUSTOMER',
  METRIC_NAME         => 'SNOWFLAKE.CORE.ACCEPTED_VALUES',
  ARGUMENT_NAME       => 'C_MKTSEGMENT',
  ARGUMENT_EXPRESSION => 'C_MKTSEGMENT IN (''BUILDING'',''FURNITURE'',''AUTOMOBILE'',''HOUSEHOLD'',''MACHINERY'')'));
```

## What we changed from the article

| Article | This implementation |
|---|---|
| Empty `catch (e) {}` hides attach failures | Errors are collected and returned; a failed rule stays `'N'` and is retried |
| Values pasted into SQL text | `?` binds for values plus regex validation of identifiers |
| Multi-column `WHERE` with pasted values | `WHERE RULE_NAME = ?`, plus a uniqueness guard query |
| `NULL` DMF result can pass silently | `NULL` is treated as an error |
| No current-status view | `VW_DQ_LATEST`: one row per rule, `PASS` / `ISSUE` / `NOT_RUN` |

## Known limitations

- `DMF_DB.PUBLIC` is hardcoded in both procedures.
- `ACTIVE_FLAG = 'N'` stops measurement but does **not** detach the DMF.
- `APPLY_PENDING_DMFS` resets `DATA_METRIC_SCHEDULE` on tables that still have pending rules.
- The yearly cron (`USING CRON 0 1 1 1 * UTC`) is intentional: the framework, not Snowflake's
  scheduler, drives execution. Use a real cadence in production.

## Stretch goals

- Wrap `CALL RUN_DMFS_MANUALLY()` in a Snowflake **TASK** to run after each data load
- Detach the DMF when `ACTIVE_FLAG = 'N'` (`DROP DATA METRIC FUNCTION`)
- Lesson 02: put a semantic view on `VW_DQ_LATEST` for natural-language status questions

## Cleanup

```sql
-- run 99_cleanup.sql, then confirm:
SHOW DATABASES LIKE 'DMF_DB';   -- should return nothing
```
