# 01 · Metadata-driven data quality

Manage Snowflake **Data Metric Functions (DMFs)** from one control table instead of one script per rule.
**One row = one rule.** To add a rule, insert a row. The procedures stay the same.

| | |
|---|---|
| **Level** | Intermediate: you can read SQL joins and have run a stored procedure |
| **Edition** | Enterprise or higher (needed for DMFs) |
| **Needs** | The `SNOWFLAKE_SAMPLE_DATA` share, an XS warehouse, and the grants listed in ACT 0 |
| **Data** | About 9.5 million rows copied from TPC-H SF1 |

## The problem

```sql
ALTER TABLE DIM_CUSTOMER ADD DATA METRIC FUNCTION SNOWFLAKE.CORE.NULL_COUNT ON (C_PHONE);
```

100 tables × 5 checks = **500 statements** to maintain by hand, with no central record of which rules exist, which
ran, or which failed.

## The idea

```
DQ_RULES (one row per rule)
   |
   +--> SYNC_DQ_RULES()   attaches or detaches the DMFs, so Snowflake matches the table
   |
   +--> RUN_DQ_CHECKS()   asks Snowflake to evaluate every rule now
            |
            +--> DQ_RESULTS   every measurement
            +--> DQ_ALERTS    only what needs action
            +--> DQ_RUN_LOG   one row per run
                     |
                     +--> views: scorecard, trend, open alerts    + DQ_FAILED_ROWS() for the bad rows
```

**Start with one check by hand**, so you know what the framework automates. After ACT 1, run:

```sql
SELECT SNOWFLAKE.CORE.NULL_COUNT(SELECT C_PHONE FROM DMF_DEMO_DB.SALES.DIM_CUSTOMER);   -- 0 = healthy
```

A DMF returns **one number**. An **expectation** such as `VALUE = 0` decides whether that number is a pass.

## What you will learn

- System, custom, allowed-value, pattern (regex) and referential-integrity checks
- Native expectations and table schedules, and where to see them in Snowsight
- Drilling down from a count to the exact failing rows
- Testing a monitoring system: plant known defects, then prove each one is found with no false alarms
- Quarantining and repairing data without losing the attached checks

## Walkthrough

Everything is created and owned by `SYSADMIN` (ACT 0 switches to it). Don't build it as `ACCOUNTADMIN`: a later run as
`SYSADMIN` would fail with "Insufficient privileges". Every name is fully qualified (`DMF_DEMO_DB.DQ.…`), so each
statement runs on its own. You still pick the warehouse in ACT 0.

Run [01_setup_and_run.sql](01_setup_and_run.sql) from top to bottom, one ACT at a time. Each ACT starts with a box that
says why it exists and what you should see.

| ACT | What happens | You should see |
|---|---|---|
| 0–1 | Sandbox and data | Row counts for 8 tables |
| 2–4 | Control tables, procedures, views | Everything created, still empty |
| 5–6 | Register 19 rules, then attach them | `Attached: 19. Detached: 0. Errors: none` |
| 7 | Baseline on clean data | 19 pass, score 100% |
| 8–9 | A bad load arrives; run again | 4 pass, 15 issues, score 21.1% |
| 10 | Add a rule with one `INSERT` | 20 rules, 16 issues |
| 11 | Quarantine, repair, run again | 20 pass, back to 100% |
| 12 | Scheduling, alerts and cost in production | Mostly optional statements |

Presenting it? The script header has a 20-minute run sheet.

## Design decisions

| A simple version often does this | This lesson does this | Why |
|---|---|---|
| Hides errors in an empty `catch` | Stores them in `LAST_ERROR` and retries on the next sync | A rule that was never attached looks like a rule that passes |
| Treats a missing result as fine | Reports `ERROR`, never `PASS` | Broken monitoring must be visible |
| Pastes values into SQL text | Checks every name against a strict pattern and binds values | Prevents SQL injection from the rules table |
| Puts rules and data in one schema | Uses `DQ` for the framework and `SALES` for the data | One governance schema can watch many data schemas |

## Check yourself

1. You run `CREATE OR REPLACE TABLE` on a monitored table. What happens to its checks?
2. `LI_PART_FK` and `LI_SUPPLIER_FK` both pass for a row, but `LI_PARTSUPP_FK` fails. How is that possible?
3. Why does the baseline run come before the bad load?

<details><summary>Answers</summary>

1. The new table has no DMFs attached. The next run reports `ERROR` ("Expectation not found"), not a pass. Use
   `INSERT OVERWRITE` to replace rows and keep the checks.
2. The part is real and the supplier is real, but that supplier has no contract for that part. Only a check on both
   columns together can see it.
3. A check that fires on clean data is noise. The baseline proves the rules are right before you trust an alert.
</details>

## Known limitations

- The framework location `DMF_DEMO_DB.DQ` is fixed inside the procedures.
- The expected defect counts are for TPCH_SF1 only.
- Attached checks run on a schedule and use serverless credits until you clean up.

## Next step

[Ask Claude about data quality](extension-claude-mcp/README.md): a semantic view, an agent and an MCP server on top of
this lesson.

## Cleanup

Did you build the extension? Run [its cleanup](extension-claude-mcp/99_cleanup.sql) first. Then run
[99_cleanup.sql](99_cleanup.sql), which drops `DMF_DEMO_DB`.

## Credit

Based on [Stop Writing Data Quality Scripts, Start Writing Metadata](https://cloudyard.in/2026/11/stop-writing-data-quality-scripts-start-writing-metadata/)
by Sachin Mittal.
