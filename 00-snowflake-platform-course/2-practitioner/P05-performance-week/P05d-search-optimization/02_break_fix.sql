/* =====================================================================================================
   P05d · 02_break_fix.sql : "we turned Search Optimization on and the lookup is still slow"
   -----------------------------------------------------------------------------------------------------
   THE SITUATION
     For the July-August fraud review, someone made TXN_2025_BF and ran ADD SEARCH OPTIMIZATION on it
     "to make everything fast". The serverless bill went up, yet the investigators' reference lookup still
     scans everything.

   YOUR JOB
     1. Find out what is actually optimized and what it costs.
     2. Find out why the investigators' query doesn't benefit.
     3. Scope Search Optimization to what is really searched (ACCOUNT_ID and exact TXN_REFERENCE values),
        and fix the query.
   ===================================================================================================== */
USE ROLE FR_DATA_ENGINEER;
USE WAREHOUSE FC_PERF_WH;
USE SCHEMA FINCORE_RAW.PERF_LAB;

-- ---------------------------------------------------------------------------------------------------
-- SETUP (about 1 min + a few minutes of background build on ~5M rows)
-- ---------------------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE FINCORE_RAW.PERF_LAB.TXN_2025_BF AS
SELECT * FROM FINCORE_RAW.PERF_LAB.TXN_2025 WHERE TXN_DATE BETWEEN '2025-07-01' AND '2025-08-31' ORDER BY TXN_DATE, ACCOUNT_ID;
ALTER TABLE FINCORE_RAW.PERF_LAB.TXN_2025_BF ADD SEARCH OPTIMIZATION;
-- ---------------------------------------------------------------------------------------------------

-- The investigators' query (they paste references in any case, so someone added LOWER on both sides)
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05D_BF_QUERY', $$
SELECT TXN_ID, ACCOUNT_ID, TXN_TS, AMOUNT FROM FINCORE_RAW.PERF_LAB.TXN_2025_BF
WHERE LOWER(TXN_REFERENCE) = LOWER('upi/fraud0000042/mule')$$);

-- YOUR TURN 1: what is optimized? List the methods and targets, and the build progress and storage.



-- YOUR TURN 2: why doesn't the query use it? Fix the query (references are always stored in UPPER case;
--   make the application upper-case the input instead). Measure as P05D_BF_QUERY_FIXED.



-- YOUR TURN 3: scope it down. Keep only EQUALITY(ACCOUNT_ID) and EQUALITY(TXN_REFERENCE).
--   (Either drop the methods you don't need, or drop all and add back exactly two. Which costs less? Why?)



-- Then run 03_prove.sql (wait until the rebuild shows progress 100 if you dropped and re-added)
