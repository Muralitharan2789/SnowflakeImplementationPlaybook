/* =====================================================================================================
   F03 · 02_break_fix.sql : "A backfill of late transactions just landed"
   -----------------------------------------------------------------------------------------------------
   The core banking team found about 20M transactions that were never sent. They appended them to
   TRANSACTIONS in whatever order they came out of their system.

   CHALLENGE (30 min):
     1. Measure what the backfill did: single-day PCT_SCANNED and average_depth, before vs after.
     2. Fix it so single-day queries scan under 5% again.
     3. Decide how to KEEP it fixed, because from P01 onwards new transactions arrive every few minutes.
        Write your decision (and its cost reasoning) in the lesson worksheet: periodic sorted rewrite vs a clustering key
        with automatic clustering.
   ===================================================================================================== */
USE ROLE SYSADMIN;
USE WAREHOUSE FC_TRANSFORM_WH;

-- 1a. Before: record the numbers
CALL FINCORE_ADMIN.OPS.MEASURE_PRUNING(
  $$SELECT SUM(AMOUNT) FROM FINCORE_RAW.CORE_BANKING.TRANSACTIONS WHERE TXN_DATE = '2025-06-15'$$);

-- ------------------------------ the backfill: don't change, just run ------------------------------
-- Run it ONCE. Re-running adds another ~20M rows. To undo a second run:
--   DELETE FROM FINCORE_RAW.CORE_BANKING.TRANSACTIONS WHERE TXN_ID >= 1000000000000;  then run the INSERT once.
INSERT INTO FINCORE_RAW.CORE_BANKING.TRANSACTIONS
SELECT TXN_ID + 1000000000000 AS TXN_ID,           -- new ids, no clash with existing rows
       ACCOUNT_ID, TXN_TS, TXN_DATE, TXN_TYPE, CHANNEL, AMOUNT, CURRENCY, MERCHANT_CATEGORY
FROM FINCORE_SRC.CORE_BANKING.TRANSACTIONS SAMPLE ROW (20);
-- ---------------------------------------------------------------------------------------------------

-- 1b. After: measure again (same query + average_depth)



-- 2. Your fix here (hint: you can rewrite a table in place, sorted, without changing its name or grants)



-- 3. Optional: if you choose a clustering key, add it here, check SHOW TABLES "cluster_by" and
--    "automatic_clustering" columns, and look up AUTOMATIC_CLUSTERING_HISTORY to see what it costs.
