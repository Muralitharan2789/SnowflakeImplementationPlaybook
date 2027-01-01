/* =====================================================================================================
   F02 · 01_lab.sql : Warehouse sizing with evidence
   ===================================================================================================== */


/* =====================================================================================================
   SECTION 1: Test warehouses
   ===================================================================================================== */
USE ROLE SYSADMIN;
CREATE WAREHOUSE IF NOT EXISTS FC_TEST_XS WAREHOUSE_SIZE='XSMALL' AUTO_SUSPEND=60 AUTO_RESUME=TRUE INITIALLY_SUSPENDED=TRUE COMMENT='F02 sizing test (temporary)';
CREATE WAREHOUSE IF NOT EXISTS FC_TEST_S  WAREHOUSE_SIZE='SMALL'  AUTO_SUSPEND=60 AUTO_RESUME=TRUE INITIALLY_SUSPENDED=TRUE COMMENT='F02 sizing test (temporary)';
CREATE WAREHOUSE IF NOT EXISTS FC_TEST_M  WAREHOUSE_SIZE='MEDIUM' AUTO_SUSPEND=60 AUTO_RESUME=TRUE INITIALLY_SUSPENDED=TRUE COMMENT='F02 sizing test (temporary)';

USE ROLE ACCOUNTADMIN;
ALTER WAREHOUSE FC_TEST_XS SET RESOURCE_MONITOR = FC_MONTHLY_RM;
ALTER WAREHOUSE FC_TEST_S  SET RESOURCE_MONITOR = FC_MONTHLY_RM;
ALTER WAREHOUSE FC_TEST_M  SET RESOURCE_MONITOR = FC_MONTHLY_RM;
USE ROLE SYSADMIN;


/* =====================================================================================================
   SECTION 2: Same query, three sizes
   -----------------------------------------------------------------------------------------------------
   NOTE: Each size up doubles the compute nodes and the credit rate (XS=1, S=2, M=4, L=8 credits/hour
   for Gen1 standard warehouses; this account's warehouses are Gen2, check the credit consumption table
   for their rate). The test: does the runtime halve each time you double?
   ===================================================================================================== */
ALTER SESSION SET USE_CACHED_RESULT = FALSE;     -- every run must really execute

-- The heavy query: monthly spend by region and channel over 100M transactions (3 tables).
-- Run it once per warehouse: the warehouse and the F02_SIZE_* tag must match (03_prove.sql checks the tags).
--   Run 1: USE WAREHOUSE FC_TEST_XS;  ALTER SESSION SET QUERY_TAG = 'F02_SIZE_XS';
--   Run 2: USE WAREHOUSE FC_TEST_S;   ALTER SESSION SET QUERY_TAG = 'F02_SIZE_S';
--   Run 3: USE WAREHOUSE FC_TEST_M;   ALTER SESSION SET QUERY_TAG = 'F02_SIZE_M';
-- Change only the two lines marked >>> between runs (or use 01_lab.ipynb, which has one cell per size).

USE WAREHOUSE FC_TEST_XS;                        -- >>>
ALTER SESSION SET QUERY_TAG = 'F02_SIZE_XS';     -- >>>

SELECT b.REGION,
       t.CHANNEL,
       DATE_TRUNC('month', t.TXN_DATE) AS TXN_MONTH,
       COUNT(*)                        AS TXN_COUNT,
       SUM(t.AMOUNT)                   AS TOTAL_AMOUNT,
       COUNT(DISTINCT t.ACCOUNT_ID)    AS ACTIVE_ACCOUNTS
FROM FINCORE_SRC.CORE_BANKING.TRANSACTIONS t
JOIN FINCORE_SRC.CORE_BANKING.ACCOUNTS     a ON a.ACCOUNT_ID = t.ACCOUNT_ID
JOIN FINCORE_SRC.CORE_BANKING.BRANCHES     b ON b.BRANCH_ID  = a.BRANCH_ID
GROUP BY 1, 2, 3
ORDER BY 1, 2, 3;

-- After all three runs: compare them. QUERY_HISTORY_BY_SESSION is real-time (no ACCOUNT_USAGE delay).
ALTER SESSION UNSET QUERY_TAG;
USE WAREHOUSE FC_ADMIN_WH;

SELECT QUERY_TAG,
       WAREHOUSE_SIZE,
       ROUND(TOTAL_ELAPSED_TIME / 1000, 1)                         AS ELAPSED_S,
       ROUND(BYTES_SCANNED / POWER(1024, 3), 2)                    AS GB_SCANNED,
       --ROUND(BYTES_SPILLED_TO_LOCAL_STORAGE  / POWER(1024, 3), 2)  AS GB_SPILL_LOCAL,
       --ROUND(BYTES_SPILLED_TO_REMOTE_STORAGE / POWER(1024, 3), 2)  AS GB_SPILL_REMOTE
       -- YOUR TURN 1: add two columns
       --   CREDITS_PER_HOUR : 1 / 2 / 4 for X-Small / Small / Medium (CASE on WAREHOUSE_SIZE)
       --   EST_CREDITS      : ELAPSED_S / 3600 * CREDITS_PER_HOUR
       --                      (this ignores the 60 s minimum per resume: why is that fair for a busy warehouse?)
FROM TABLE(FINCORE_ADMIN.INFORMATION_SCHEMA.QUERY_HISTORY_BY_SESSION(RESULT_LIMIT => 1000))
WHERE QUERY_TAG LIKE 'F02_SIZE_%'
  AND QUERY_TYPE = 'SELECT'
ORDER BY START_TIME;

-- Spill per run. The INFORMATION_SCHEMA history functions above have no spill columns, so spill comes from
-- ACCOUNT_USAGE (needs ACCOUNTADMIN here; the runs can take up to ~45 min to appear).
USE ROLE ACCOUNTADMIN;
SELECT QUERY_TAG, WAREHOUSE_SIZE,
       ROUND(TOTAL_ELAPSED_TIME / 1000, 1)                        AS ELAPSED_S,
       ROUND(BYTES_SCANNED / POWER(1024, 3), 2)                   AS GB_SCANNED,
       ROUND(BYTES_SPILLED_TO_LOCAL_STORAGE  / POWER(1024, 3), 2) AS GB_SPILL_LOCAL,
       ROUND(BYTES_SPILLED_TO_REMOTE_STORAGE / POWER(1024, 3), 2) AS GB_SPILL_REMOTE
FROM SNOWFLAKE.ACCOUNT_USAGE.QUERY_HISTORY
WHERE QUERY_TAG LIKE 'F02_SIZE_%' AND QUERY_TYPE = 'SELECT'
  AND START_TIME >= DATEADD(day, -1, CURRENT_TIMESTAMP())
ORDER BY START_TIME;
USE ROLE SYSADMIN;

-- Write your answer in the lesson worksheet: which size would you run this on nightly, and which for an analyst who wants it in under 10 s?


/* =====================================================================================================
   SECTION 3: Concurrency (scale OUT, not up)
   -----------------------------------------------------------------------------------------------------
   NOTE: One cluster runs a limited number of queries at once (MAX_CONCURRENCY_LEVEL, default 8). Extra
   queries queue. A multi-cluster warehouse adds clusters while there's a queue (STANDARD policy starts
   them quickly; ECONOMY waits until there's enough work to keep a new cluster busy about 6 minutes).
   ===================================================================================================== */

-- FC_BI_WH is owned by ACCOUNTADMIN in this course setup, so 3a/3b alter it as ACCOUNTADMIN.
-- 3a. Force a single cluster, then run from your terminal (from the folder that contains 00-snowflake-platform-course):
--     python 00-snowflake-platform-course/1-foundations/F02-warehouse-sizing/concurrency_test.py --connection fincore --n 16 --tag F02_CONC_1C
USE ROLE ACCOUNTADMIN;
ALTER WAREHOUSE FC_BI_WH SET MAX_CLUSTER_COUNT = 1;

-- 3b. When it finishes, allow 3 clusters and run again with --tag F02_CONC_3C
ALTER WAREHOUSE FC_BI_WH SET MAX_CLUSTER_COUNT = 3 SCALING_POLICY = 'STANDARD';
USE ROLE SYSADMIN;

-- 3c. Compare. QUERY_HISTORY (not _BY_SESSION) because the queries ran in the Python session.
--     The time range keeps the lookup fast; widen it if you ran the test more than 6 hours ago.
SELECT QUERY_TAG,
       COUNT(*)                                        AS QUERIES,
       MAX(CLUSTER_NUMBER)                             AS CLUSTERS_USED,
       ROUND(AVG(QUEUED_OVERLOAD_TIME) / 1000, 1)      AS AVG_QUEUED_S,
       ROUND(MAX(QUEUED_OVERLOAD_TIME) / 1000, 1)      AS MAX_QUEUED_S,
       ROUND(AVG(EXECUTION_TIME) / 1000, 1)            AS AVG_EXEC_S,
       DATEDIFF(second, MIN(START_TIME), MAX(END_TIME)) AS WALL_CLOCK_S
FROM TABLE(FINCORE_ADMIN.INFORMATION_SCHEMA.QUERY_HISTORY(
       END_TIME_RANGE_START => DATEADD('hour', -6, CURRENT_TIMESTAMP()), RESULT_LIMIT => 10000))
WHERE QUERY_TAG IN ('F02_CONC_1C', 'F02_CONC_3C')
  AND QUERY_TYPE = 'SELECT'
GROUP BY 1 ORDER BY 1;

-- YOUR TURN 2: three clusters cost up to 3x per hour while they run. Using WALL_CLOCK_S and CLUSTERS_USED,
--   estimate the credits for each run. Was scaling out more expensive in total, or about the same? Why?



/* =====================================================================================================
   SECTION 4 (optional): Gen1 vs Gen2  -- VERIFY: Gen1 availability in your region (this account: AWS ap-northeast-1)
   -----------------------------------------------------------------------------------------------------
   The FC_ warehouses in this account are already Gen2 (RESOURCE_CONSTRAINT = STANDARD_GEN_2), so the
   comparison is against a Gen1 X-Small. The two generations have different credit rates: compare
   estimated credits too, not just runtime. Check the current Snowflake credit consumption table.
   ===================================================================================================== */
-- CREATE WAREHOUSE IF NOT EXISTS FC_TEST_XS_G1
--   WAREHOUSE_SIZE = 'XSMALL' RESOURCE_CONSTRAINT = 'STANDARD_GEN_1'
--   AUTO_SUSPEND = 60 AUTO_RESUME = TRUE INITIALLY_SUSPENDED = TRUE COMMENT = 'F02 Gen1 test (temporary)';
-- Re-run the section 2 query on it with QUERY_TAG = 'F02_SIZE_XS_G1' and compare ELAPSED_S with F02_SIZE_XS.

ALTER SESSION UNSET USE_CACHED_RESULT;
-- Next: 02_break_fix.sql
