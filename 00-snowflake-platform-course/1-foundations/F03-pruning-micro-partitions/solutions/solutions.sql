/* F03 solutions: try first, then compare. */

-- Same role as the lab: objects created here must be owned by SYSADMIN, never ACCOUNTADMIN.
USE ROLE SYSADMIN;
USE WAREHOUSE FC_TRANSFORM_WH;

-- ===== YOUR TURN 1 =====
ALTER WAREHOUSE FC_TRANSFORM_WH SET WAREHOUSE_SIZE = 'MEDIUM';
CREATE OR REPLACE TABLE FINCORE_RAW.CORE_BANKING.TRANSACTIONS AS
SELECT * FROM FINCORE_SRC.CORE_BANKING.TRANSACTIONS
ORDER BY TXN_DATE, ACCOUNT_ID;
ALTER WAREHOUSE FC_TRANSFORM_WH SET WAREHOUSE_SIZE = 'XSMALL';

/* ===== YOUR TURN 2: typical results on the sorted table =====
   F1 TXN_DATE = day            good     (~0.1-0.5%: one or two partitions)
   F2 TXN_DATE BETWEEN month    good     (~3%: one month of 36)
   F3 TO_CHAR(TXN_DATE,...)     usually none: Snowflake can't use min/max through a string conversion
   F4 YEAR()/MONTH()            measure it: Snowflake can prune through some date functions; record what YOU saw
   F5 TXN_TS range              good: TXN_TS is correlated with TXN_DATE, so its min/max per partition is narrow too
   F6 ACCOUNT_ID = x            none (100%): every partition's ACCOUNT_ID range covers almost everything -> P05 Search Optimization
   F7 dates via a join          good: runtime (join) pruning uses the values from the small side
   The lesson: write filters as plain comparisons on the stored column (F1, F2, F5). Make that a coding standard.
*/

-- ===== Break/fix =====
-- 1b. After the backfill: PCT_SCANNED jumps (the ~20M new rows are spread over every date) and average_depth rises.
CALL FINCORE_ADMIN.OPS.MEASURE_PRUNING(
  $$SELECT SUM(AMOUNT) FROM FINCORE_RAW.CORE_BANKING.TRANSACTIONS WHERE TXN_DATE = '2025-06-15'$$);
SELECT PARSE_JSON(SYSTEM$CLUSTERING_INFORMATION('FINCORE_RAW.CORE_BANKING.TRANSACTIONS', '(TXN_DATE)')):average_depth::FLOAT;

-- 2. Rewrite in place, sorted. INSERT OVERWRITE keeps the table object, its grants and its Time Travel history.
ALTER WAREHOUSE FC_TRANSFORM_WH SET WAREHOUSE_SIZE = 'MEDIUM';
INSERT OVERWRITE INTO FINCORE_RAW.CORE_BANKING.TRANSACTIONS
SELECT * FROM FINCORE_RAW.CORE_BANKING.TRANSACTIONS ORDER BY TXN_DATE, ACCOUNT_ID;
ALTER WAREHOUSE FC_TRANSFORM_WH SET WAREHOUSE_SIZE = 'XSMALL';

/* 3. Keeping it fixed: decision reasoning
   - New data from P01 arrives in roughly date order (today's transactions). That's naturally well clustered,
     so a clustering key would have very little work to do.
   - Late/backfilled data is the problem. Options:
       a) CLUSTER BY (TXN_DATE): automatic clustering (serverless) re-sorts only affected partitions in the
          background. No scheduling, but it costs credits you don't directly control. Watch
          SNOWFLAKE.ACCOUNT_USAGE.AUTOMATIC_CLUSTERING_HISTORY.
       b) Periodic sorted rewrite of only the affected date range (or the whole table) on your own warehouse:
          predictable cost, but you have to schedule it.
   - A good FinCore answer: clustering key on TXN_DATE (or DATE_TRUNC('month', TXN_DATE) for a huge table)
     once the table is large and receives late data regularly. Rewrite manually for one-off backfills.
     Cluster keys are a choice for big (multi-TB), frequently filtered tables, not a default for every table.
*/
-- ALTER TABLE FINCORE_RAW.CORE_BANKING.TRANSACTIONS CLUSTER BY (TXN_DATE);
-- ALTER TABLE FINCORE_RAW.CORE_BANKING.TRANSACTIONS SUSPEND RECLUSTER;   -- pause it while you're not using it

/* ===== Skip Test answers =====
Q1. SELECT OPERATOR_STATISTICS:pruning:partitions_scanned, OPERATOR_STATISTICS:pruning:partitions_total
    FROM TABLE(GET_QUERY_OPERATOR_STATS(LAST_QUERY_ID())) WHERE OPERATOR_TYPE = 'TableScan';
Q2. SELECT SYSTEM$CLUSTERING_INFORMATION('db.sch.tbl', '(TXN_DATE)');  average_depth matters most
    (lower is better; close to 1 is ideal), backed up by the partition_depth_histogram.
Q3. (a) good, (b) none, (c) good (correlated with the sort column), (d) none.
Q4. Sorted CTAS / INSERT OVERWRITE on a big warehouse: one predictable pass. Use CLUSTER BY + automatic
    clustering when the table keeps getting data that breaks the order and you don't want to schedule rewrites.
*/
