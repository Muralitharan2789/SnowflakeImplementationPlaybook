/* =====================================================================================================
   P05c · 01_lab.sql : Clustering keys: decide, measure and cost it
   ===================================================================================================== */
USE ROLE FR_DATA_ENGINEER;
USE WAREHOUSE FC_PERF_WH;
USE SCHEMA FINCORE_RAW.PERF_LAB;


/* =====================================================================================================
   SECTION 1: The problem: 2024 history in random order (about 1-2 min on XS)
   ===================================================================================================== */
CREATE OR REPLACE TABLE FINCORE_RAW.PERF_LAB.TXN_2024_RANDOM AS
SELECT * FROM FINCORE_SRC.CORE_BANKING.TRANSACTIONS
WHERE TXN_DATE BETWEEN '2024-01-01' AND '2024-12-31';      -- source is in random order on purpose

-- The 3 access shapes (QD = one day, QA = one account all year, QDA = one account one month)
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05C_RANDOM_QD',
  $$SELECT COUNT(*), SUM(AMOUNT) FROM FINCORE_RAW.PERF_LAB.TXN_2024_RANDOM WHERE TXN_DATE = '2024-06-15'$$);
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05C_RANDOM_QA',
  $$SELECT COUNT(*), SUM(AMOUNT) FROM FINCORE_RAW.PERF_LAB.TXN_2024_RANDOM WHERE ACCOUNT_ID = 424242$$);
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05C_RANDOM_QDA',
  $$SELECT COUNT(*), SUM(AMOUNT) FROM FINCORE_RAW.PERF_LAB.TXN_2024_RANDOM
    WHERE ACCOUNT_ID = 424242 AND TXN_DATE BETWEEN '2024-06-01' AND '2024-06-30'$$);

SELECT PARSE_JSON(SYSTEM$CLUSTERING_INFORMATION('FINCORE_RAW.PERF_LAB.TXN_2024_RANDOM', '(TXN_DATE)')) AS INFO;


/* =====================================================================================================
   SECTION 2: Alternate best approach: clustering key + automatic clustering. Start it NOW.
   -----------------------------------------------------------------------------------------------------
   Estimate first. A good habit: never switch on a serverless feature without a cost number.
   VERIFY: SYSTEM$ESTIMATE_AUTOMATIC_CLUSTERING_COSTS is newer; if your account doesn't have it, note
   "no estimate available" and rely on the measured credits in section 6.
   ===================================================================================================== */
CREATE OR REPLACE TABLE FINCORE_RAW.PERF_LAB.TXN_2024_AUTO CLONE FINCORE_RAW.PERF_LAB.TXN_2024_RANDOM;      -- same random data, zero copy

SELECT SYSTEM$ESTIMATE_AUTOMATIC_CLUSTERING_COSTS('FINCORE_RAW.PERF_LAB.TXN_2024_AUTO', '(TXN_DATE)') AS ESTIMATE;  -- VERIFY
-- Write the estimate (initial clustering + monthly maintenance) in the ADR.

ALTER TABLE FINCORE_RAW.PERF_LAB.TXN_2024_AUTO CLUSTER BY (TXN_DATE);
SHOW TABLES LIKE 'TXN_2024_AUTO' IN SCHEMA FINCORE_RAW.PERF_LAB;  -- cluster_by = LINEAR(TXN_DATE), automatic_clustering = ON
-- Background clustering usually starts within minutes and can take 15-60 min on 33M rows. Carry on.


/* =====================================================================================================
   SECTION 3: Existing approach: a sorted rewrite (what F03 did)
   ===================================================================================================== */
ALTER WAREHOUSE FC_PERF_WH SET WAREHOUSE_SIZE = 'MEDIUM';
CREATE OR REPLACE TABLE FINCORE_RAW.PERF_LAB.TXN_2024_SORTED AS
SELECT * FROM FINCORE_RAW.PERF_LAB.TXN_2024_RANDOM ORDER BY TXN_DATE, ACCOUNT_ID;
ALTER WAREHOUSE FC_PERF_WH SET WAREHOUSE_SIZE = 'XSMALL';
-- Note the elapsed time of the CTAS (Query History): that's the warehouse cost of this approach.

CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05C_SORTED_QD',
  $$SELECT COUNT(*), SUM(AMOUNT) FROM FINCORE_RAW.PERF_LAB.TXN_2024_SORTED WHERE TXN_DATE = '2024-06-15'$$);
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05C_SORTED_QA',
  $$SELECT COUNT(*), SUM(AMOUNT) FROM FINCORE_RAW.PERF_LAB.TXN_2024_SORTED WHERE ACCOUNT_ID = 424242$$);
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05C_SORTED_QDA',
  $$SELECT COUNT(*), SUM(AMOUNT) FROM FINCORE_RAW.PERF_LAB.TXN_2024_SORTED
    WHERE ACCOUNT_ID = 424242 AND TXN_DATE BETWEEN '2024-06-01' AND '2024-06-30'$$);


/* =====================================================================================================
   SECTION 4: The other access path
   -----------------------------------------------------------------------------------------------------
   4a. YOUR TURN 1: before running anything, PREDICT in the ADR: on TXN_2024_SORTED, sorted by
       (TXN_DATE, ACCOUNT_ID), does the ACCOUNT_ID part help QDA? Then check with numbers:
       how many micro-partitions does one day occupy?
   ===================================================================================================== */
SELECT PARSE_JSON(SYSTEM$CLUSTERING_INFORMATION('FINCORE_RAW.PERF_LAB.TXN_2024_SORTED', '(TXN_DATE)')):total_partition_count::INT
       AS PARTITIONS,
       (SELECT COUNT(DISTINCT TXN_DATE) FROM FINCORE_RAW.PERF_LAB.TXN_2024_SORTED) AS DAYS;
-- partitions / days = partitions per day. If it's below 1, a day shares a partition with other days, and the
-- account order inside it is mixed again across days. Compare QDA vs QD above.



/* 4b. YOUR TURN 2: build TXN_2024_BY_ACCT, sorted by ACCOUNT_ID (on MEDIUM, then back to XS), and measure
       QD, QA and QDA on it with labels P05C_BYACCT_QD / _QA / _QDA. Fill in the 3x3 table in the ADR. */




/* =====================================================================================================
   SECTION 5: Late data arrives (it always does)
   -----------------------------------------------------------------------------------------------------
   A branch system re-sends 2M old 2024 transactions in random order. Load them into BOTH tables.
   Wait until section 6 shows TXN_2024_AUTO has finished its first clustering (average_depth low).
   ===================================================================================================== */
INSERT INTO FINCORE_RAW.PERF_LAB.TXN_2024_SORTED
SELECT TXN_ID + 2000000000000, ACCOUNT_ID, TXN_TS, TXN_DATE, TXN_TYPE, CHANNEL, AMOUNT, CURRENCY, MERCHANT_CATEGORY
FROM FINCORE_RAW.PERF_LAB.TXN_2024_RANDOM SAMPLE ROW (6);
INSERT INTO FINCORE_RAW.PERF_LAB.TXN_2024_AUTO
SELECT TXN_ID + 2000000000000, ACCOUNT_ID, TXN_TS, TXN_DATE, TXN_TYPE, CHANNEL, AMOUNT, CURRENCY, MERCHANT_CATEGORY
FROM FINCORE_RAW.PERF_LAB.TXN_2024_RANDOM SAMPLE ROW (6);

-- Pruning after the late load, before any repair
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05C_SORTED_QD_LATE',
  $$SELECT COUNT(*), SUM(AMOUNT) FROM FINCORE_RAW.PERF_LAB.TXN_2024_SORTED WHERE TXN_DATE = '2024-06-15'$$);
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05C_AUTO_QD_LATE',
  $$SELECT COUNT(*), SUM(AMOUNT) FROM FINCORE_RAW.PERF_LAB.TXN_2024_AUTO WHERE TXN_DATE = '2024-06-15'$$);

-- YOUR TURN 3: repair TXN_2024_SORTED the existing way (re-sort in place, keep the table object and grants),
--   then measure QD again as P05C_SORTED_QD_REPAIRED. Record the warehouse size and elapsed time of the repair.
--   Do nothing to TXN_2024_AUTO: automatic clustering repairs it in the background. Measure it in section 6.




/* =====================================================================================================
   SECTION 6: Check back on automatic clustering (repeat until it's done)
   ===================================================================================================== */
SELECT PARSE_JSON(SYSTEM$CLUSTERING_INFORMATION('FINCORE_RAW.PERF_LAB.TXN_2024_AUTO', '(TXN_DATE)')):average_depth::FLOAT AS AVG_DEPTH;

-- What it has cost so far (credits are serverless: not in your warehouse bill, not in FC_MONTHLY_RM)
SELECT START_TIME, END_TIME, CREDITS_USED, NUM_BYTES_RECLUSTERED, NUM_ROWS_RECLUSTERED
FROM TABLE(FINCORE_RAW.INFORMATION_SCHEMA.AUTOMATIC_CLUSTERING_HISTORY(
       DATE_RANGE_START => DATEADD('day', -1, CURRENT_TIMESTAMP()),
       TABLE_NAME       => 'FINCORE_RAW.PERF_LAB.TXN_2024_AUTO'))
ORDER BY START_TIME;

-- When AVG_DEPTH is low (under ~3), measure the 3 shapes plus the late-data repair
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05C_AUTO_QD',
  $$SELECT COUNT(*), SUM(AMOUNT) FROM FINCORE_RAW.PERF_LAB.TXN_2024_AUTO WHERE TXN_DATE = '2024-06-15'$$);
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05C_AUTO_QA',
  $$SELECT COUNT(*), SUM(AMOUNT) FROM FINCORE_RAW.PERF_LAB.TXN_2024_AUTO WHERE ACCOUNT_ID = 424242$$);
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05C_AUTO_QDA',
  $$SELECT COUNT(*), SUM(AMOUNT) FROM FINCORE_RAW.PERF_LAB.TXN_2024_AUTO
    WHERE ACCOUNT_ID = 424242 AND TXN_DATE BETWEEN '2024-06-01' AND '2024-06-30'$$);

-- Scoreboard
SELECT LABEL, PCT_SCANNED, PARTITIONS_SCANNED, PARTITIONS_TOTAL, ELAPSED_MS
FROM FINCORE_ADMIN.OPS.PERF_EVIDENCE
WHERE LABEL LIKE 'P05C_%'
QUALIFY ROW_NUMBER() OVER (PARTITION BY LABEL ORDER BY RUN_AT DESC) = 1
ORDER BY LABEL;

-- Next: 02_break_fix.sql
