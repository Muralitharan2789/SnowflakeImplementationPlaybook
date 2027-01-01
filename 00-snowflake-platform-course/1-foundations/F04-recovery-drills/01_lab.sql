/* =====================================================================================================
   F04 · 01_lab.sql : Recovery drills
   ===================================================================================================== */
USE ROLE SYSADMIN;
USE WAREHOUSE FC_TRANSFORM_WH;

-- Reference table we'll break later
CREATE OR REPLACE TABLE FINCORE_RAW.CORE_BANKING.BRANCHES AS
SELECT * FROM FINCORE_SRC.CORE_BANKING.BRANCHES;


/* =====================================================================================================
   SECTION 1: Retention per layer
   -----------------------------------------------------------------------------------------------------
   NOTE: DATA_RETENTION_TIME_IN_DAYS can be set on account, database, schema or table; the lowest level
   wins. Enterprise allows 0-90 days for permanent objects; transient and temporary tables allow 0-1.
   ===================================================================================================== */
SHOW DATABASES LIKE 'FINCORE_%';
SELECT "name", "retention_time" FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()));

-- YOUR TURN 1: set retention RAW 7, CORE 30, ANALYTICS 7, ADMIN 1 (FINCORE_SRC: leave it).
--   In the lesson worksheet, write ONE line per layer explaining the choice (think: can RAW be reloaded from files?
--   Is CORE expensive to rebuild? Is ANALYTICS rebuilt from CORE?).



/* =====================================================================================================
   SECTION 2: Incident A: a bad UPDATE
   ===================================================================================================== */
-- Before: remember the truth
SELECT CHANNEL, COUNT(*) AS N, SUM(AMOUNT) AS TOTAL
FROM FINCORE_RAW.CORE_BANKING.TRANSACTIONS
WHERE TXN_DATE BETWEEN '2025-06-01' AND '2025-06-30'
GROUP BY 1 ORDER BY 1;

-- The mistake (someone forgot part of their WHERE clause)
UPDATE FINCORE_RAW.CORE_BANKING.TRANSACTIONS
SET AMOUNT = 0
WHERE CHANNEL = 'ATM' AND TXN_DATE BETWEEN '2025-06-01' AND '2025-06-30';

-- 2a. In a real incident nobody hands you the query id. Find it in query history.
--     The QUERY_HISTORY table function is real-time and covers the last 7 days (the time range keeps it fast).
--     It has no ROWS_UPDATED column; SNOWFLAKE.ACCOUNT_USAGE.QUERY_HISTORY does, but lags by up to 45 min.
SELECT QUERY_ID, START_TIME, USER_NAME, ROLE_NAME, LEFT(QUERY_TEXT, 120) AS QUERY_TEXT
FROM TABLE(FINCORE_ADMIN.INFORMATION_SCHEMA.QUERY_HISTORY(
       END_TIME_RANGE_START => DATEADD('day', -1, CURRENT_TIMESTAMP()), RESULT_LIMIT => 1000))
WHERE QUERY_TYPE = 'UPDATE'
  AND QUERY_TEXT ILIKE '%TRANSACTIONS%'
  AND EXECUTION_STATUS = 'SUCCESS'
ORDER BY START_TIME DESC
LIMIT 5;

SET BAD_QID = '<paste the QUERY_ID of the bad UPDATE here>';
-- If your account rejects $BAD_QID inside BEFORE(...) below, paste the id as a quoted literal instead.

-- 2b. Look at the data as it was just before that statement (no restore yet, just a read)
SELECT CHANNEL, COUNT(*) AS N, SUM(AMOUNT) AS TOTAL
FROM FINCORE_RAW.CORE_BANKING.TRANSACTIONS BEFORE (STATEMENT => $BAD_QID)
WHERE TXN_DATE BETWEEN '2025-06-01' AND '2025-06-30'
GROUP BY 1 ORDER BY 1;

-- 2c. Restore: clone the table as it was, then swap names in one atomic step.
CREATE OR REPLACE TABLE FINCORE_RAW.CORE_BANKING.TRANSACTIONS_RESTORE
  CLONE FINCORE_RAW.CORE_BANKING.TRANSACTIONS BEFORE (STATEMENT => $BAD_QID);

ALTER TABLE FINCORE_RAW.CORE_BANKING.TRANSACTIONS SWAP WITH FINCORE_RAW.CORE_BANKING.TRANSACTIONS_RESTORE;

-- TRANSACTIONS is now the good data; TRANSACTIONS_RESTORE now holds the bad version. Check, then drop it.
SELECT COUNT_IF(AMOUNT = 0) AS ZERO_AMOUNTS FROM FINCORE_RAW.CORE_BANKING.TRANSACTIONS
WHERE TXN_DATE BETWEEN '2025-06-01' AND '2025-06-30';      -- expect 0
DROP TABLE FINCORE_RAW.CORE_BANKING.TRANSACTIONS_RESTORE;


/* =====================================================================================================
   SECTION 3: Incident B: a dropped table, and the trap
   ===================================================================================================== */
DROP TABLE FINCORE_RAW.CORE_BANKING.BRANCHES;
UNDROP TABLE FINCORE_RAW.CORE_BANKING.BRANCHES;            -- easy case
SELECT COUNT(*) FROM FINCORE_RAW.CORE_BANKING.BRANCHES;    -- 200

-- The trap: dropped, then someone "helpfully" recreates it empty
DROP TABLE FINCORE_RAW.CORE_BANKING.BRANCHES;
CREATE TABLE FINCORE_RAW.CORE_BANKING.BRANCHES (BRANCH_ID INT, BRANCH_NAME STRING);
UNDROP TABLE FINCORE_RAW.CORE_BANKING.BRANCHES;            -- fails. Read the error.

-- YOUR TURN 2: get the original 200-row BRANCHES back under its own name, and keep the empty
--   impostor as BRANCHES_IMPOSTOR (then drop the impostor). Hint: SHOW TABLES HISTORY shows dropped versions.



/* =====================================================================================================
   SECTION 4: A developer copy that costs nothing (until it changes)
   ===================================================================================================== */
CREATE OR REPLACE DATABASE FINCORE_RAW_DEV CLONE FINCORE_RAW;

-- Storage owned by each table. A fresh clone owns ~0 active bytes: it points at RAW's micro-partitions.
-- (TABLE_STORAGE_METRICS can lag by a few minutes.)
SELECT TABLE_CATALOG, TABLE_NAME, ROUND(ACTIVE_BYTES / POWER(1024, 2), 1) AS ACTIVE_MB,
       ROUND(TIME_TRAVEL_BYTES / POWER(1024, 2), 1) AS TT_MB, CLONE_GROUP_ID
FROM FINCORE_RAW_DEV.INFORMATION_SCHEMA.TABLE_STORAGE_METRICS
WHERE TABLE_SCHEMA = 'CORE_BANKING' AND TABLE_DROPPED IS NULL;

-- A developer deletes a month in their copy
DELETE FROM FINCORE_RAW_DEV.CORE_BANKING.TRANSACTIONS WHERE TXN_DATE BETWEEN '2024-01-01' AND '2024-01-31';

-- YOUR TURN 3: after a few minutes, re-run the storage query for the dev TRANSACTIONS table.
--   (a) Did RAW's TRANSACTIONS change? Check its row count.
--   (b) How many MB does the dev copy own now, and why that much (not 0, and not the whole table)?
--   Write both answers in the lesson worksheet.



/* =====================================================================================================
   SECTION 5: Transient tables, for data you can rebuild
   ===================================================================================================== */
CREATE OR REPLACE TRANSIENT TABLE FINCORE_RAW.LANDING.TMP_STAGE_EXAMPLE (ID INT) DATA_RETENTION_TIME_IN_DAYS = 0;
SHOW TABLES LIKE 'TMP_STAGE_EXAMPLE' IN SCHEMA FINCORE_RAW.LANDING;
SELECT "name", "kind", "retention_time" FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()));
DROP TABLE FINCORE_RAW.LANDING.TMP_STAGE_EXAMPLE;
-- Transient = no Fail-safe, at most 1 day of Time Travel. Use it for staging and work tables you can rebuild.

-- Next: 02_break_fix.sql
