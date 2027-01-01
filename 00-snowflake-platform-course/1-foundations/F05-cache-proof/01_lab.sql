/* =====================================================================================================
   F05 · 01_lab.sql : Prove which cache answered each query
   ===================================================================================================== */
USE ROLE SYSADMIN;
USE WAREHOUSE FC_TRANSFORM_WH;

-- A 2025-only working copy (about 33M rows) we can safely change during the experiments
CREATE OR REPLACE TABLE FINCORE_ADMIN.OPS.F05_TXN_2025 AS
SELECT * FROM FINCORE_RAW.CORE_BANKING.TRANSACTIONS
WHERE TXN_DATE BETWEEN '2025-01-01' AND '2025-12-31';

-- Evidence table: we write our measurements here; 03_prove.sql reads it
CREATE OR REPLACE TABLE FINCORE_ADMIN.OPS.F05_EVIDENCE (
  TEST STRING, QUERY_ID STRING, NOTE STRING, CAPTURED_AT TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP());

-- Handy view of this session's F05 queries
-- (run this whenever the lab says "check the evidence")
--   SELECT QUERY_TAG, QUERY_ID, ROUND(TOTAL_ELAPSED_TIME/1000,2) AS ELAPSED_S, BYTES_SCANNED, WAREHOUSE_NAME
--   FROM TABLE(FINCORE_ADMIN.INFORMATION_SCHEMA.QUERY_HISTORY_BY_SESSION(RESULT_LIMIT => 200))
--   WHERE QUERY_TAG LIKE 'F05_%' ORDER BY START_TIME;


/* =====================================================================================================
   SECTION 1: Metadata, with no warehouse at all
   ===================================================================================================== */
USE WAREHOUSE FC_BI_WH;
ALTER WAREHOUSE FC_BI_WH SUSPEND;        -- if it says "cannot be suspended", it's already suspended. Carry on.
ALTER SESSION SET USE_CACHED_RESULT = FALSE;
ALTER SESSION SET QUERY_TAG = 'F05_META';

SELECT COUNT(*), MIN(TXN_DATE), MAX(TXN_DATE) FROM FINCORE_ADMIN.OPS.F05_TXN_2025;
SET META_QID = LAST_QUERY_ID();          -- SET needs no warehouse

SHOW WAREHOUSES LIKE 'FC_BI_WH';         -- look at the "state" column: still SUSPENDED, so no compute was used
-- (Don't SELECT from RESULT_SCAN here: that SELECT itself would resume the warehouse.)
-- Open the COUNT query in Snowsight's Query Profile: it says METADATA-BASED RESULT.

INSERT INTO FINCORE_ADMIN.OPS.F05_EVIDENCE (TEST, QUERY_ID) SELECT 'META', $META_QID;   -- this resumes the warehouse, and that's fine now


/* =====================================================================================================
   SECTION 2: Result cache
   ===================================================================================================== */
ALTER SESSION SET USE_CACHED_RESULT = TRUE;

ALTER SESSION SET QUERY_TAG = 'F05_RESULT_1';
SELECT CHANNEL, MERCHANT_CATEGORY, COUNT(*) AS N, SUM(AMOUNT) AS TOTAL
FROM FINCORE_ADMIN.OPS.F05_TXN_2025 GROUP BY 1, 2 ORDER BY 1, 2;
INSERT INTO FINCORE_ADMIN.OPS.F05_EVIDENCE (TEST, QUERY_ID) SELECT 'RESULT_1', LAST_QUERY_ID(-1);

ALTER SESSION SET QUERY_TAG = 'F05_RESULT_2';
SELECT CHANNEL, MERCHANT_CATEGORY, COUNT(*) AS N, SUM(AMOUNT) AS TOTAL
FROM FINCORE_ADMIN.OPS.F05_TXN_2025 GROUP BY 1, 2 ORDER BY 1, 2;
INSERT INTO FINCORE_ADMIN.OPS.F05_EVIDENCE (TEST, QUERY_ID) SELECT 'RESULT_2', LAST_QUERY_ID(-1);
-- Check the evidence: RESULT_2 should show BYTES_SCANNED = 0 and near-zero time (Query Profile: QUERY RESULT REUSE).

-- YOUR TURN 1: predict first (write it in the lesson worksheet), then test each variation. Before each test, run
--   the original query once so it's freshly cached. Tag each test F05_VAR_A ... F05_VAR_E and check BYTES_SCANNED.
--   A. Same query, but with extra spaces and lower-case keywords
--   B. Same query, run as ACCOUNTADMIN instead of SYSADMIN
--   C. INSERT one row into F05_TXN_2025, then the original query again
--   D. The original query plus:  WHERE TXN_TS <= CURRENT_TIMESTAMP()
--   E. The original query plus:  WHERE TXN_DATE <= CURRENT_DATE()     (run it twice)
--   After test B, switch back with USE ROLE SYSADMIN before continuing (the rest of the lab runs as SYSADMIN).



/* =====================================================================================================
   SECTION 3: Warehouse (local disk) cache, cold vs warm
   ===================================================================================================== */
ALTER SESSION SET USE_CACHED_RESULT = FALSE;   -- force real execution so only the warehouse cache can help
ALTER WAREHOUSE FC_BI_WH SUSPEND;              -- empties its local cache (ignore "cannot be suspended")

ALTER SESSION SET QUERY_TAG = 'F05_WH_COLD';
SELECT MERCHANT_CATEGORY, AVG(AMOUNT), MAX(AMOUNT) FROM FINCORE_ADMIN.OPS.F05_TXN_2025 GROUP BY 1;
INSERT INTO FINCORE_ADMIN.OPS.F05_EVIDENCE (TEST, QUERY_ID) SELECT 'WH_COLD', LAST_QUERY_ID(-1);

ALTER SESSION SET QUERY_TAG = 'F05_WH_WARM';
SELECT MERCHANT_CATEGORY, AVG(AMOUNT), MAX(AMOUNT) FROM FINCORE_ADMIN.OPS.F05_TXN_2025 GROUP BY 1;
INSERT INTO FINCORE_ADMIN.OPS.F05_EVIDENCE (TEST, QUERY_ID) SELECT 'WH_WARM', LAST_QUERY_ID(-1);

ALTER SESSION UNSET QUERY_TAG;

-- YOUR TURN 2: for the WH_COLD and WH_WARM query ids in F05_EVIDENCE, return
--   percentage scanned from cache and elapsed time. Hint: GET_QUERY_OPERATOR_STATS(<query_id>),
--   OPERATOR_TYPE = 'TableScan', OPERATOR_STATISTICS:io:percentage_scanned_from_cache



ALTER SESSION UNSET USE_CACHED_RESULT;
-- Next: 02_break_fix.sql
