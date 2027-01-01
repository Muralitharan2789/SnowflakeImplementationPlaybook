/* F04 solutions: try first, then compare. */

-- Same role as the lab: objects created here must be owned by SYSADMIN, never ACCOUNTADMIN.
USE ROLE SYSADMIN;
USE WAREHOUSE FC_TRANSFORM_WH;

-- ===== YOUR TURN 1 =====
ALTER DATABASE FINCORE_RAW       SET DATA_RETENTION_TIME_IN_DAYS = 7;   -- can be reloaded from files; a week covers a bad weekend
ALTER DATABASE FINCORE_CORE      SET DATA_RETENTION_TIME_IN_DAYS = 30;  -- expensive to rebuild, holds history (SCD2)
ALTER DATABASE FINCORE_ANALYTICS SET DATA_RETENTION_TIME_IN_DAYS = 7;   -- rebuilt from CORE by pipelines
ALTER DATABASE FINCORE_ADMIN     SET DATA_RETENTION_TIME_IN_DAYS = 1;   -- logs and baselines, low value
-- Note: tables that already have their own retention keep it. Lower levels override higher ones.

-- ===== YOUR TURN 2 =====
SHOW TABLES HISTORY LIKE 'BRANCHES' IN SCHEMA FINCORE_RAW.CORE_BANKING;   -- shows the live one and the dropped one
ALTER TABLE FINCORE_RAW.CORE_BANKING.BRANCHES RENAME TO FINCORE_RAW.CORE_BANKING.BRANCHES_IMPOSTOR;
UNDROP TABLE FINCORE_RAW.CORE_BANKING.BRANCHES;                         -- restores the most recently dropped version
SELECT COUNT(*) FROM FINCORE_RAW.CORE_BANKING.BRANCHES;                 -- 200
DROP TABLE FINCORE_RAW.CORE_BANKING.BRANCHES_IMPOSTOR;

-- ===== YOUR TURN 3 =====
SELECT COUNT(*) FROM FINCORE_RAW.CORE_BANKING.TRANSACTIONS;             -- unchanged: clones are independent
SELECT TABLE_NAME, ROUND(ACTIVE_BYTES/POWER(1024,2),1) AS ACTIVE_MB, ROUND(TIME_TRAVEL_BYTES/POWER(1024,2),1) AS TT_MB
FROM FINCORE_RAW_DEV.INFORMATION_SCHEMA.TABLE_STORAGE_METRICS
WHERE TABLE_SCHEMA = 'CORE_BANKING' AND TABLE_NAME = 'TRANSACTIONS' AND TABLE_DROPPED IS NULL;
-- The dev table now owns the micro-partitions that the DELETE rewrote: the January 2024 partitions
-- (the table is sorted by date, so that's a small, contiguous set). Not 0, and not the whole table.
-- In an unsorted table the same DELETE would touch almost every partition and the clone would own almost
-- a full copy. Clustering affects clone cost too.

-- ===== Break/fix: investigate =====
-- (INFORMATION_SCHEMA.QUERY_HISTORY has no ROWS_UPDATED/ROWS_DELETED; for row counts use
--  SNOWFLAKE.ACCOUNT_USAGE.QUERY_HISTORY as ACCOUNTADMIN, up to ~45 min later.)
SELECT QUERY_ID, START_TIME, QUERY_TYPE, LEFT(QUERY_TEXT, 100) AS QUERY_TEXT
FROM TABLE(FINCORE_ADMIN.INFORMATION_SCHEMA.QUERY_HISTORY(
       END_TIME_RANGE_START => DATEADD('day', -1, CURRENT_TIMESTAMP()), RESULT_LIMIT => 1000))
WHERE (QUERY_TEXT ILIKE '%CORE_BANKING.TRANSACTIONS%' OR QUERY_TEXT ILIKE '%CORE_BANKING.BRANCHES%')
  AND QUERY_TYPE IN ('UPDATE', 'DELETE', 'DROP', 'CREATE_TABLE', 'INSERT')
  AND EXECUTION_STATUS = 'SUCCESS'
ORDER BY START_TIME DESC LIMIT 10;

-- ===== Break/fix: restore TRANSACTIONS to just before the FIRST bad statement (the UPDATE) =====
SET FIRST_BAD_QID = '<QUERY_ID of the UPDATE ... AMOUNT * 100>';
CREATE OR REPLACE TABLE FINCORE_RAW.CORE_BANKING.TRANSACTIONS_RESTORE
  CLONE FINCORE_RAW.CORE_BANKING.TRANSACTIONS BEFORE (STATEMENT => $FIRST_BAD_QID);
ALTER TABLE FINCORE_RAW.CORE_BANKING.TRANSACTIONS SWAP WITH FINCORE_RAW.CORE_BANKING.TRANSACTIONS_RESTORE;
DROP TABLE FINCORE_RAW.CORE_BANKING.TRANSACTIONS_RESTORE;
-- Caution in real life: restoring to before the first bad statement also undoes any GOOD writes made since.
-- If loads ran in between, restore to a side table and MERGE only the damaged rows back instead.

-- ===== Break/fix: restore BRANCHES =====
ALTER TABLE FINCORE_RAW.CORE_BANKING.BRANCHES RENAME TO FINCORE_RAW.CORE_BANKING.BRANCHES_IMPOSTOR;
UNDROP TABLE FINCORE_RAW.CORE_BANKING.BRANCHES;
DROP TABLE FINCORE_RAW.CORE_BANKING.BRANCHES_IMPOSTOR;

/* ===== Skip Test answers =====
Q1. Find it in INFORMATION_SCHEMA.QUERY_HISTORY() (or ACCOUNT_USAGE.QUERY_HISTORY if older than 7 days), then:
    CREATE TABLE T_RESTORE CLONE T BEFORE (STATEMENT => '<qid>'); ALTER TABLE T SWAP WITH T_RESTORE; DROP TABLE T_RESTORE;
Q2. ALTER TABLE X RENAME TO X_NEW; UNDROP TABLE X;
Q3. CREATE DATABASE D_COPY CLONE D AT (OFFSET => -7200);  Day 1 cost: ~0 storage (metadata only). You pay
    only for partitions changed in the clone afterwards. Note: works only if 2 hours is inside the retention period.
Q4. Permanent: Time Travel 0-90 days (Enterprise) + 7 days Fail-safe. Transient: Time Travel 0-1 day,
    no Fail-safe. Use transient for landing/staging/work tables that can be rebuilt (e.g. FINCORE_RAW.LANDING),
    and for dev/test databases.
*/
