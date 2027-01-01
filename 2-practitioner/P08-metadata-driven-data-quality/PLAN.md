# P08 (was Lesson 01): Metadata-Driven Data Quality with DMFs

Source: https://cloudyard.in/2026/11/stop-writing-data-quality-scripts-start-writing-metadata/ (Sachin Mittal, 9 Nov 2026)

## Core idea
One row in a control table = one data quality rule. Stored procedures read the table, attach
Data Metric Functions (DMFs) to tables, run them, and log results. Add a rule with an INSERT, not a new script.

## Concepts to learn
- [ ] Data Metric Functions: built-in (`SNOWFLAKE.CORE.NULL_COUNT`, `DUPLICATE_COUNT`, `ACCEPTED_VALUES`) vs custom
- [ ] `ALTER TABLE ... ADD DATA METRIC FUNCTION ... ON (col)`
- [ ] `DATA_METRIC_SCHEDULE` (one per table)
- [ ] `INFORMATION_SCHEMA.DATA_METRIC_FUNCTION_REFERENCES` to verify attachments
- [ ] `SYSTEM$DATA_METRIC_SCAN` for DMFs that take arguments (ACCEPTED_VALUES)
- [ ] JavaScript stored procedures, `EXECUTE AS CALLER`
- [ ] Audit log vs alerts table design

## Steps
1. [ ] Create sample DB/tables (`01_setup_and_run.sql`, section 1)
2. [ ] Create the custom DMF
3. [ ] Create `DMF_METADATA` control table and insert rules
4. [ ] Create `APPLY_PENDING_DMFS` procedure, run it, verify attachments
5. [ ] Create audit and alert tables
6. [ ] Create `RUN_DMFS_MANUALLY` procedure, call it, read the results
7. [ ] Create the `VW_DQ_LATEST` view (latest result per rule: PASS / ISSUE / NOT_RUN)
8. [ ] Add a new rule by INSERT only; re-run both procedures

9. [ ] Clean up: run `99_cleanup.sql` and confirm `SHOW DATABASES LIKE 'DMF_DB'` returns nothing

## Things to watch (critique)
- The article's apply procedure swallows errors in an empty catch, so failures are silent. Our version collects them.
- Schema and DB names are hardcoded in the article. Ours uses a variable-free `CURRENT_DATABASE()` approach.
- SQL is built by string concatenation. Validate identifiers (ours does).
- DMFs generally need Enterprise edition or higher. Check your account first.

## Stretch goals
- Add a Snowflake TASK to call the runner on a schedule.
- Add `ACTIVE_FLAG = 'N'` handling that detaches DMFs (`DROP DATA METRIC FUNCTION`).
- Read the follow-up post "Claude Meets Snowflake DMF" (13 Nov 2026).

## Notes
(write what you learn here)
