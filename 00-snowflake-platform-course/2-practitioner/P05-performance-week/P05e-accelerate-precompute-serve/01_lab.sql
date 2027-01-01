/* =====================================================================================================
   P05e · 01_lab.sql : Accelerate, precompute and serve
   -----------------------------------------------------------------------------------------------------
   Three problems, each solved twice: the existing approach (kept) and the alternate best approach (added).
   ===================================================================================================== */
USE ROLE FR_DATA_ENGINEER;
USE WAREHOUSE FC_PERF_WH;
USE SCHEMA FINCORE_RAW.PERF_LAB;
ALTER WAREHOUSE FC_PERF_WH SET ENABLE_QUERY_ACCELERATION = FALSE;   -- clean start


/* =====================================================================================================
   PART A: The month-end big scan
   -----------------------------------------------------------------------------------------------------
   Audit asks for every high-value TRAVEL transaction over three years, per account. 100M rows, nothing to prune
   on, few rows survive the filter.
   ===================================================================================================== */
-- A1 baseline on XS
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05E_QAS_OFF', $$
SELECT ACCOUNT_ID, COUNT(*) AS TXNS, SUM(AMOUNT) AS AMT
FROM FINCORE_RAW.PERF_LAB.TXN
WHERE AMOUNT > 49900 AND MERCHANT_CATEGORY = 'TRAVEL'
GROUP BY ACCOUNT_ID
$$);

-- A2 existing approach: resize for the big job
ALTER WAREHOUSE FC_PERF_WH SET WAREHOUSE_SIZE = 'MEDIUM';
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05E_QAS_MEDIUM', $$
SELECT ACCOUNT_ID, COUNT(*) AS TXNS, SUM(AMOUNT) AS AMT
FROM FINCORE_RAW.PERF_LAB.TXN
WHERE AMOUNT > 49900 AND MERCHANT_CATEGORY = 'TRAVEL'
GROUP BY ACCOUNT_ID
$$);
ALTER WAREHOUSE FC_PERF_WH SET WAREHOUSE_SIZE = 'XSMALL';

-- A3 would Query Acceleration help THIS query? Ask before switching anything on.
SET QAS_QID = (SELECT QUERY_ID FROM FINCORE_ADMIN.OPS.PERF_EVIDENCE
               WHERE LABEL = 'P05E_QAS_OFF' ORDER BY RUN_AT DESC LIMIT 1);
SELECT PARSE_JSON(SYSTEM$ESTIMATE_QUERY_ACCELERATION($QAS_QID)) AS ESTIMATE;
-- Read: status (eligible / ineligible), originalQueryTime, upperLimitScaleFactor, estimatedQueryTimes per factor.
-- If it says ineligible, write down the reason in the lesson worksheet: that IS a result. Still do A4:
-- enabling QAS on an ineligible query does nothing (and costs nothing), and A5 / 03_prove.sql need P05E_QAS_ON.

-- Account-wide: which queries in the last week would have benefited most? (ACCOUNT_USAGE delay applies)
SELECT QUERY_ID, WAREHOUSE_NAME, WAREHOUSE_SIZE, ROUND(ELIGIBLE_QUERY_ACCELERATION_TIME, 1) AS ELIGIBLE_S,
       UPPER_LIMIT_SCALE_FACTOR, LEFT(QUERY_TEXT, 80) AS QUERY_START
FROM SNOWFLAKE.ACCOUNT_USAGE.QUERY_ACCELERATION_ELIGIBLE
WHERE START_TIME > DATEADD('day', -7, CURRENT_TIMESTAMP())
ORDER BY ELIGIBLE_QUERY_ACCELERATION_TIME DESC
LIMIT 10;

-- A4 alternate best approach: Query Acceleration on the XS warehouse, with a ceiling.
-- YOUR TURN 1: enable it with a max scale factor you chose from the estimate (write why in the lesson worksheet),
--   then measure the same query as P05E_QAS_ON.



-- Did acceleration actually run? (VERIFY: column names in your edition)
SELECT QUERY_ID, ROUND(TOTAL_ELAPSED_TIME / 1000, 1) AS ELAPSED_S,
       QUERY_ACCELERATION_BYTES_SCANNED, QUERY_ACCELERATION_PARTITIONS_SCANNED,
       QUERY_ACCELERATION_UPPER_LIMIT_SCALE_FACTOR
FROM TABLE(FINCORE_ADMIN.INFORMATION_SCHEMA.QUERY_HISTORY_BY_SESSION(RESULT_LIMIT => 200))
WHERE QUERY_ID = (SELECT QUERY_ID FROM FINCORE_ADMIN.OPS.PERF_EVIDENCE WHERE LABEL = 'P05E_QAS_ON' ORDER BY RUN_AT DESC LIMIT 1);

-- What it cost (serverless, billed separately from the warehouse)
SELECT START_TIME, END_TIME, CREDITS_USED, NUM_FILES_SCANNED, NUM_BYTES_SCANNED
FROM TABLE(FINCORE_ADMIN.INFORMATION_SCHEMA.QUERY_ACCELERATION_HISTORY(
       DATE_RANGE_START => DATEADD('hour', -3, CURRENT_TIMESTAMP()),
       WAREHOUSE_NAME   => 'FC_PERF_WH'));

-- A5 same result in all three?
CALL FINCORE_ADMIN.OPS.PERF_COMPARE('P05E_QAS_OFF', 'P05E_QAS_ON');
CALL FINCORE_ADMIN.OPS.PERF_COMPARE('P05E_QAS_OFF', 'P05E_QAS_MEDIUM');
-- Cost per run: XS + QAS credits vs MEDIUM (credits/h x elapsed). 4 credits/h is the Gen1 MEDIUM rate; if
-- FC_PERF_WH is Gen2 (SHOW WAREHOUSES, "resource_constraint"), use the Gen2 rate. Write both in the matrix.


/* =====================================================================================================
   PART B: The dashboard aggregation: materialized view (existing) and dynamic table (alternate)
   ===================================================================================================== */
-- B1 the tile, straight from the base table (before any MV exists)
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05E_TILE_BASE', $$
SELECT TXN_DATE, CHANNEL, SUM(AMOUNT) AS AMT
FROM FINCORE_RAW.PERF_LAB.TXN_2025
WHERE TXN_DATE BETWEEN '2025-10-01' AND '2025-12-31'
GROUP BY TXN_DATE, CHANNEL
$$);

-- B2 existing approach: a materialized view
CREATE OR REPLACE MATERIALIZED VIEW FINCORE_RAW.PERF_LAB.MV_DAILY_CHANNEL
COMMENT = 'P05e: daily totals per channel (existing approach for repeated aggregations)'
AS
SELECT TXN_DATE, CHANNEL, COUNT(*) AS TXNS, SUM(AMOUNT) AS AMT
FROM FINCORE_RAW.PERF_LAB.TXN_2025
GROUP BY TXN_DATE, CHANNEL;

-- The SAME tile query, still naming the base table
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05E_TILE_MV', $$
SELECT TXN_DATE, CHANNEL, SUM(AMOUNT) AS AMT
FROM FINCORE_RAW.PERF_LAB.TXN_2025
WHERE TXN_DATE BETWEEN '2025-10-01' AND '2025-12-31'
GROUP BY TXN_DATE, CHANNEL
$$);

-- YOUR TURN 2: prove the optimizer read MV_DAILY_CHANNEL instead of TXN_2025.
--   Hint: GET_QUERY_OPERATOR_STATS on P05E_TILE_MV's query id, OPERATOR_ATTRIBUTES of the TableScan.



CALL FINCORE_ADMIN.OPS.PERF_COMPARE('P05E_TILE_BASE', 'P05E_TILE_MV');

-- B3 the requirement changes: the same tile BY REGION (transactions -> accounts -> branches).
--    Run this ON ITS OWN. It is SUPPOSED to fail: materialized views can't contain joins. (If you run the
--    whole file at once it stops here; carry on from the next statement.)
CREATE OR REPLACE MATERIALIZED VIEW FINCORE_RAW.PERF_LAB.MV_DAILY_REGION_CHANNEL AS
SELECT t.TXN_DATE, b.REGION, t.CHANNEL, COUNT(*) AS TXNS, SUM(t.AMOUNT) AS AMT
FROM FINCORE_RAW.PERF_LAB.TXN_2025 t
JOIN FINCORE_RAW.PERF_LAB.ACCOUNTS a ON a.ACCOUNT_ID = t.ACCOUNT_ID
JOIN FINCORE_RAW.PERF_LAB.BRANCHES b ON b.BRANCH_ID  = a.BRANCH_ID
GROUP BY 1, 2, 3;

-- The region tile from the base tables (what the dashboard would run without a precompute)
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05E_REGION_BASE', $$
SELECT t.TXN_DATE, b.REGION, t.CHANNEL, SUM(t.AMOUNT) AS AMT
FROM FINCORE_RAW.PERF_LAB.TXN_2025 t
JOIN FINCORE_RAW.PERF_LAB.ACCOUNTS a ON a.ACCOUNT_ID = t.ACCOUNT_ID
JOIN FINCORE_RAW.PERF_LAB.BRANCHES b ON b.BRANCH_ID  = a.BRANCH_ID
WHERE t.TXN_DATE BETWEEN '2025-10-01' AND '2025-12-31'
GROUP BY 1, 2, 3
$$);

-- B4 alternate best approach: a dynamic table
-- YOUR TURN 3: create DT_DAILY_REGION_CHANNEL with TARGET_LAG = '1 hour', WAREHOUSE = FC_PERF_WH, holding
--   TXN_DATE, REGION, CHANNEL, TXNS, AMT for all of 2025. Then check its refresh mode (and the reason).



SHOW DYNAMIC TABLES LIKE 'DT_DAILY_REGION_CHANNEL' IN SCHEMA FINCORE_RAW.PERF_LAB;
SELECT "name", "target_lag", "refresh_mode", "refresh_mode_reason", "scheduling_state"
FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()));

-- The region tile from the DT (queries must name the DT: there is no automatic rewrite)
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05E_REGION_DT', $$
SELECT TXN_DATE, REGION, CHANNEL, SUM(AMT) AS AMT
FROM FINCORE_RAW.PERF_LAB.DT_DAILY_REGION_CHANNEL
WHERE TXN_DATE BETWEEN '2025-10-01' AND '2025-12-31'
GROUP BY 1, 2, 3
$$);
CALL FINCORE_ADMIN.OPS.PERF_COMPARE('P05E_REGION_BASE', 'P05E_REGION_DT');

-- B5 freshness: 1,000 new transactions arrive for 2025-12-31
INSERT INTO FINCORE_RAW.PERF_LAB.TXN_2025
SELECT TXN_ID + 3000000000000, ACCOUNT_ID, TXN_TS, TXN_DATE, TXN_TYPE, CHANNEL, AMOUNT, CURRENCY,
       MERCHANT_CATEGORY, TXN_REFERENCE, META
FROM FINCORE_RAW.PERF_LAB.TXN_2025 WHERE TXN_DATE = '2025-12-31' LIMIT 1000;

SELECT 'MV'   AS SOURCE, SUM(TXNS) AS TXNS_DEC31 FROM FINCORE_RAW.PERF_LAB.MV_DAILY_CHANNEL        WHERE TXN_DATE = '2025-12-31' UNION ALL
SELECT 'DT',             SUM(TXNS)              FROM FINCORE_RAW.PERF_LAB.DT_DAILY_REGION_CHANNEL WHERE TXN_DATE = '2025-12-31' UNION ALL
SELECT 'BASE',           COUNT(*)               FROM FINCORE_RAW.PERF_LAB.TXN_2025                WHERE TXN_DATE = '2025-12-31';
-- MV = BASE straight away (Snowflake combines the MV with not-yet-maintained changes at query time).
-- DT is behind until its next refresh (within 1 hour). Force one to see it catch up:
ALTER DYNAMIC TABLE FINCORE_RAW.PERF_LAB.DT_DAILY_REGION_CHANNEL REFRESH;

-- B6 what each costs to keep current
SELECT * FROM TABLE(FINCORE_RAW.INFORMATION_SCHEMA.MATERIALIZED_VIEW_REFRESH_HISTORY(
  DATE_RANGE_START => DATEADD('hour', -3, CURRENT_TIMESTAMP()),
  MATERIALIZED_VIEW_NAME => 'FINCORE_RAW.PERF_LAB.MV_DAILY_CHANNEL'));
SELECT NAME, STATE, REFRESH_ACTION, REFRESH_TRIGGER, DATA_TIMESTAMP,
       DATEDIFF('second', REFRESH_START_TIME, REFRESH_END_TIME) AS REFRESH_S
FROM TABLE(FINCORE_RAW.INFORMATION_SCHEMA.DYNAMIC_TABLE_REFRESH_HISTORY(
  NAME => 'FINCORE_RAW.PERF_LAB.DT_DAILY_REGION_CHANNEL'))
ORDER BY DATA_TIMESTAMP DESC;
-- MV maintenance is serverless; DT refreshes run on FC_PERF_WH (your warehouse, your resource monitor).


/* =====================================================================================================
   PART C (optional): Serving an app: multi-cluster standard warehouse (existing) vs interactive (alternate)
   -----------------------------------------------------------------------------------------------------
   VERIFY: interactive tables/warehouses are a newer feature with region limits and their own pricing.
   If any statement in C2 fails as unsupported, stop here, mark Part C "design-only" in the matrix, and fill
   it in from the documentation instead. Hybrid tables: design-only in this lesson (see the matrix).
   ===================================================================================================== */
-- C1 existing approach: the app's lookup on the standard path (TXN_2025 already has Search Optimization on
--    ACCOUNT_ID from P05d) through the multi-cluster BI warehouse (1-3 clusters). In a terminal:
--      python 00-snowflake-platform-course/2-practitioner/P05-performance-week/P05e-accelerate-precompute-serve/lookup_load_test.py \
--             --warehouse FC_BI_WH --table FINCORE_RAW.PERF_LAB.TXN_2025 --n 200 --tag P05E_LOAD_STD

-- C2 alternate best approach: an interactive table + an interactive warehouse (VERIFY syntax)
CREATE OR REPLACE INTERACTIVE TABLE FINCORE_RAW.PERF_LAB.TXN_STATEMENTS
  CLUSTER BY (ACCOUNT_ID)
AS
SELECT ACCOUNT_ID, TXN_ID, TXN_TS, AMOUNT, CHANNEL, TXN_REFERENCE
FROM FINCORE_RAW.PERF_LAB.TXN_2025
WHERE TXN_DATE >= '2025-10-01';

USE ROLE SYSADMIN;
CREATE INTERACTIVE WAREHOUSE IF NOT EXISTS FC_INTERACTIVE_WH
  TABLES (FINCORE_RAW.PERF_LAB.TXN_STATEMENTS)
  WAREHOUSE_SIZE = 'XSMALL'
  COMMENT = 'P05e optional: interactive serving test. SUSPEND/DROP after the test.';
GRANT USAGE, OPERATE, MONITOR ON WAREHOUSE FC_INTERACTIVE_WH TO ROLE AR_WH_PERF;
USE ROLE ACCOUNTADMIN;
ALTER WAREHOUSE FC_INTERACTIVE_WH SET RESOURCE_MONITOR = FC_MONTHLY_RM;
USE ROLE SYSADMIN;
ALTER WAREHOUSE FC_INTERACTIVE_WH RESUME;
USE ROLE FR_DATA_ENGINEER;

--    In a terminal:
--      python 00-snowflake-platform-course/2-practitioner/P05-performance-week/P05e-accelerate-precompute-serve/lookup_load_test.py \
--             --warehouse FC_INTERACTIVE_WH --table FINCORE_RAW.PERF_LAB.TXN_STATEMENTS --n 200 --tag P05E_LOAD_INT

-- C3 suspend it the moment the test finishes (it may not auto-suspend like a standard warehouse)
USE ROLE SYSADMIN;
ALTER WAREHOUSE FC_INTERACTIVE_WH SUSPEND;
USE ROLE FR_DATA_ENGINEER;

-- C4 compare what the app experienced
SELECT QUERY_TAG, WAREHOUSE_NAME, COUNT(*) AS QUERIES,
       ROUND(MEDIAN(TOTAL_ELAPSED_TIME)) AS P50_MS,
       ROUND(APPROX_PERCENTILE(TOTAL_ELAPSED_TIME, 0.95)) AS P95_MS,
       ROUND(AVG(QUEUED_OVERLOAD_TIME)) AS AVG_QUEUED_MS,
       MAX(CLUSTER_NUMBER) AS CLUSTERS_USED
FROM TABLE(FINCORE_ADMIN.INFORMATION_SCHEMA.QUERY_HISTORY_BY_USER(
       USER_NAME            => CURRENT_USER(),
       END_TIME_RANGE_START => DATEADD('hour', -6, CURRENT_TIMESTAMP()),   -- widen if you ran the tests earlier
       RESULT_LIMIT         => 10000))
WHERE QUERY_TAG IN ('P05E_LOAD_STD', 'P05E_LOAD_INT') AND EXECUTION_STATUS = 'SUCCESS'
GROUP BY QUERY_TAG, WAREHOUSE_NAME;
-- YOUR TURN 4: add credits per hour for each warehouse type (from WAREHOUSE_METERING_HISTORY or the docs) to
--   the matrix, and write the "use interactive when / stay with standard when" lines.

ALTER WAREHOUSE FC_PERF_WH SET ENABLE_QUERY_ACCELERATION = FALSE;
-- Next: 02_break_fix.sql
