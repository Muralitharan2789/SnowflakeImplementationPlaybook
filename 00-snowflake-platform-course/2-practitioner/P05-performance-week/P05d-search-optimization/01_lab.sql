/* =====================================================================================================
   P05d · 01_lab.sql : Search Optimization: fraud lookups across 33M rows
   -----------------------------------------------------------------------------------------------------
   TXN_2025 (built by the week setup) is sorted by date. The needles below were planted by the setup:
     ACCOUNT_ID 424242 | TXN_REFERENCE 'UPI/FRAUD0000042/MULE' | META:device.id 'DEVX4242'
   ===================================================================================================== */
USE ROLE FR_DATA_ENGINEER;
USE WAREHOUSE FC_PERF_WH;
USE SCHEMA FINCORE_RAW.PERF_LAB;


/* =====================================================================================================
   SECTION 1: Baseline: the 7 lookups fraud runs
   ===================================================================================================== */
-- L1 one account
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05D_L1_BASE', $$
SELECT TXN_ID, TXN_TS, AMOUNT, CHANNEL FROM FINCORE_RAW.PERF_LAB.TXN_2025 WHERE ACCOUNT_ID = 424242$$);
-- L2 a reference fragment (substring)
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05D_L2_BASE', $$
SELECT TXN_ID, TXN_TS, AMOUNT, TXN_REFERENCE FROM FINCORE_RAW.PERF_LAB.TXN_2025 WHERE TXN_REFERENCE LIKE '%FRAUD0000042%'$$);
-- L3 a device id inside JSON
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05D_L3_BASE', $$
SELECT TXN_ID, TXN_TS, AMOUNT, ACCOUNT_ID FROM FINCORE_RAW.PERF_LAB.TXN_2025 WHERE META:device.id::STRING = 'DEVX4242'$$);
-- L4 a short list of accounts (a fraud ring)
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05D_L4_BASE', $$
SELECT ACCOUNT_ID, COUNT(*), SUM(AMOUNT) FROM FINCORE_RAW.PERF_LAB.TXN_2025
WHERE ACCOUNT_ID IN (424242, 1000, 77777, 500001, 1234567) GROUP BY ACCOUNT_ID$$);
-- L5 a low-selectivity filter (20% of rows)
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05D_L5_BASE', $$
SELECT COUNT(*), SUM(AMOUNT) FROM FINCORE_RAW.PERF_LAB.TXN_2025 WHERE CHANNEL = 'UPI'$$);
-- L6 a common merchant name (10% of rows)
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05D_L6_BASE', $$
SELECT COUNT(*), SUM(AMOUNT) FROM FINCORE_RAW.PERF_LAB.TXN_2025 WHERE TXN_REFERENCE LIKE '%SWIGGY%'$$);
-- L7 an email lookup on the 1M-row customer table
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05D_L7_BASE', $$
SELECT CUSTOMER_ID, FIRST_NAME, LAST_NAME FROM FINCORE_RAW.PERF_LAB.CUSTOMERS
WHERE EMAIL = (SELECT MIN(EMAIL) FROM FINCORE_RAW.PERF_LAB.CUSTOMERS WHERE CUSTOMER_ID = 4242)$$);

SELECT LABEL, PCT_SCANNED, PARTITIONS_SCANNED, PARTITIONS_TOTAL, ELAPSED_MS, ROWS_OUT
FROM FINCORE_ADMIN.OPS.PERF_EVIDENCE WHERE LABEL LIKE 'P05D_L%_BASE'
QUALIFY ROW_NUMBER() OVER (PARTITION BY LABEL ORDER BY RUN_AT DESC) = 1 ORDER BY LABEL;
-- Note L7's PARTITIONS_TOTAL. Keep it in mind for section 4.


/* =====================================================================================================
   SECTION 2: Existing approach: a second copy sorted by account
   ===================================================================================================== */
ALTER WAREHOUSE FC_PERF_WH SET WAREHOUSE_SIZE = 'MEDIUM';
CREATE OR REPLACE TABLE FINCORE_RAW.PERF_LAB.TXN_2025_BY_ACCT AS SELECT * FROM FINCORE_RAW.PERF_LAB.TXN_2025 ORDER BY ACCOUNT_ID;
ALTER WAREHOUSE FC_PERF_WH SET WAREHOUSE_SIZE = 'XSMALL';

CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05D_L1_COPY', $$
SELECT TXN_ID, TXN_TS, AMOUNT, CHANNEL FROM FINCORE_RAW.PERF_LAB.TXN_2025_BY_ACCT WHERE ACCOUNT_ID = 424242$$);
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05D_L4_COPY', $$
SELECT ACCOUNT_ID, COUNT(*), SUM(AMOUNT) FROM FINCORE_RAW.PERF_LAB.TXN_2025_BY_ACCT
WHERE ACCOUNT_ID IN (424242, 1000, 77777, 500001, 1234567) GROUP BY ACCOUNT_ID$$);

-- YOUR TURN 1: write in the lesson worksheet what this approach really costs:
--   a) extra storage (hint: SHOW TABLES ... "bytes" for both tables),
--   b) what you must build to keep the copy in sync with every new transaction,
--   c) does it help L2 and L3? What would it take to help them too?



/* =====================================================================================================
   SECTION 3: Alternate best approach: Search Optimization (estimate first, then target precisely)
   ===================================================================================================== */
SELECT SYSTEM$ESTIMATE_SEARCH_OPTIMIZATION_COSTS(
         'FINCORE_RAW.PERF_LAB.TXN_2025',
         'EQUALITY(ACCOUNT_ID), SUBSTRING(TXN_REFERENCE), EQUALITY(META:device.id)') AS ESTIMATE;
-- Record build credits, storage and monthly maintenance in the lesson worksheet BEFORE you continue.

-- YOUR TURN 2: add Search Optimization on exactly those three targets (one ALTER TABLE).



-- Watch the build (re-run until search_optimization_progress = 100)
SHOW TABLES LIKE 'TXN_2025' IN SCHEMA FINCORE_RAW.PERF_LAB;
SELECT "name", "search_optimization", "search_optimization_progress", "search_optimization_bytes", "bytes"
FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()));

DESCRIBE SEARCH OPTIMIZATION ON FINCORE_RAW.PERF_LAB.TXN_2025;   -- one row per method + target


/* =====================================================================================================
   SECTION 4: Re-measure (only after progress = 100)
   ===================================================================================================== */
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05D_L1_SOS', $$
SELECT TXN_ID, TXN_TS, AMOUNT, CHANNEL FROM FINCORE_RAW.PERF_LAB.TXN_2025 WHERE ACCOUNT_ID = 424242$$);
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05D_L2_SOS', $$
SELECT TXN_ID, TXN_TS, AMOUNT, TXN_REFERENCE FROM FINCORE_RAW.PERF_LAB.TXN_2025 WHERE TXN_REFERENCE LIKE '%FRAUD0000042%'$$);
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05D_L3_SOS', $$
SELECT TXN_ID, TXN_TS, AMOUNT, ACCOUNT_ID FROM FINCORE_RAW.PERF_LAB.TXN_2025 WHERE META:device.id::STRING = 'DEVX4242'$$);
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05D_L4_SOS', $$
SELECT ACCOUNT_ID, COUNT(*), SUM(AMOUNT) FROM FINCORE_RAW.PERF_LAB.TXN_2025
WHERE ACCOUNT_ID IN (424242, 1000, 77777, 500001, 1234567) GROUP BY ACCOUNT_ID$$);
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05D_L5_SOS', $$
SELECT COUNT(*), SUM(AMOUNT) FROM FINCORE_RAW.PERF_LAB.TXN_2025 WHERE CHANNEL = 'UPI'$$);
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05D_L6_SOS', $$
SELECT COUNT(*), SUM(AMOUNT) FROM FINCORE_RAW.PERF_LAB.TXN_2025 WHERE TXN_REFERENCE LIKE '%SWIGGY%'$$);

-- And the dashboards still prune by date (nothing about the table's order changed)
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05D_DATE_SOS', $$
SELECT COUNT(*), SUM(AMOUNT) FROM FINCORE_RAW.PERF_LAB.TXN_2025 WHERE TXN_DATE = '2025-06-15'$$);

-- Before vs copy vs Search Optimization
SELECT SPLIT_PART(LABEL, '_', 2) AS LOOKUP,
       MAX(IFF(LABEL LIKE '%_BASE', PCT_SCANNED, NULL)) AS PCT_BASE,
       MAX(IFF(LABEL LIKE '%_COPY', PCT_SCANNED, NULL)) AS PCT_COPY,
       MAX(IFF(LABEL LIKE '%_SOS',  PCT_SCANNED, NULL)) AS PCT_SOS
FROM (SELECT * FROM FINCORE_ADMIN.OPS.PERF_EVIDENCE WHERE LABEL LIKE 'P05D_L%'
      QUALIFY ROW_NUMBER() OVER (PARTITION BY LABEL ORDER BY RUN_AT DESC) = 1)
GROUP BY 1 ORDER BY 1;
-- In the Query Profile of L1_SOS, the TableScan shows partitions pruned by search optimization (VERIFY the label).
-- YOUR TURN 3 (worksheet):
--   a) L2 drops to ~1 partition but L1 only to ~10%. Why? (Hint: on how many different days does one account
--      transact in a year, and how many partitions does a day take?)
--   b) Why does L4 gain less than L1, and why does the account-sorted copy still win for L1/L4?
--   c) Why do L5 and L6 not improve? Why would adding SOS on CUSTOMERS.EMAIL (L7) not pay?


/* =====================================================================================================
   SECTION 5: What it costs
   ===================================================================================================== */
SELECT START_TIME, END_TIME, CREDITS_USED
FROM TABLE(FINCORE_RAW.INFORMATION_SCHEMA.SEARCH_OPTIMIZATION_HISTORY(
       DATE_RANGE_START => DATEADD('day', -1, CURRENT_TIMESTAMP()),
       TABLE_NAME       => 'FINCORE_RAW.PERF_LAB.TXN_2025'))
ORDER BY START_TIME;
-- Estimate vs actual: write both in the lesson worksheet. Compare the access-path storage (search_optimization_bytes)
-- with the extra copy's storage from section 2.

-- The copy has done its job as a comparison; drop it (the lesson worksheet keeps the numbers)
DROP TABLE IF EXISTS FINCORE_RAW.PERF_LAB.TXN_2025_BY_ACCT;

-- Next: 02_break_fix.sql
