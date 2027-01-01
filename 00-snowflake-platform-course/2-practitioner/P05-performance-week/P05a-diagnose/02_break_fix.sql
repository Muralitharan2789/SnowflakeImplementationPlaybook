/* =====================================================================================================
   P05a · 02_break_fix.sql : "The CFO dashboard takes 4 minutes"
   -----------------------------------------------------------------------------------------------------
   THE SITUATION
     At month-end 8 people open the CFO dashboard at the same time. Each tile is one query.
     The vendor's advice: "Upgrade FC_PERF_WH to MEDIUM". That's 4x the cost per hour.

   YOUR JOB
     1. Reproduce it and collect evidence.
     2. Prove whether MEDIUM would help.
     3. Find the real cause and fix it without changing the size.
     4. Know the two options (existing: scale up / alternate: scale out) and when each is right.
   ===================================================================================================== */
USE ROLE FR_DATA_ENGINEER;
USE WAREHOUSE FC_PERF_WH;

-- ---------------------------------------------------------------------------------------------------
-- SETUP (run this block, don't read it yet: it's what "someone" did last week)
-- ---------------------------------------------------------------------------------------------------
ALTER WAREHOUSE FC_PERF_WH SET MAX_CONCURRENCY_LEVEL = 1;
-- ---------------------------------------------------------------------------------------------------

/* STEP 1: Reproduce. In a terminal, from the playbook root folder (same script as F02, other warehouse):

     python 00-snowflake-platform-course/1-foundations/F02-warehouse-sizing/concurrency_test.py --connection fincore --warehouse FC_PERF_WH --n 8 --tag P05A_CFO

   Wait until it prints "All done". Then come back here. */

-- STEP 2: What did the dashboard users experience?
SELECT QUERY_ID, START_TIME,
       ROUND(TOTAL_ELAPSED_TIME / 1000, 1)   AS ELAPSED_S,
       ROUND(QUEUED_OVERLOAD_TIME / 1000, 1) AS QUEUED_S,
       ROUND(EXECUTION_TIME / 1000, 1)       AS EXEC_S
FROM TABLE(FINCORE_ADMIN.INFORMATION_SCHEMA.QUERY_HISTORY_BY_WAREHOUSE(
       WAREHOUSE_NAME => 'FC_PERF_WH', RESULT_LIMIT => 10000))
WHERE QUERY_TAG = 'P05A_CFO'
ORDER BY START_TIME;

-- STEP 3: Run DIAGNOSE on the slowest one (paste its id).
CALL FINCORE_ADMIN.OPS.DIAGNOSE('<slowest P05A_CFO query id>');

-- YOUR TURN 1: write, in the lesson worksheet, the answer to "would MEDIUM fix it?" using only these numbers:
--   average EXEC_S, average QUEUED_S, and what a 4x bigger warehouse does to each.

-- YOUR TURN 2: find WHY queries wait on a warehouse that has plenty of capacity.
--   Hint: look at the warehouse's parameters, not its size.



-- YOUR TURN 3: fix it. Do both, in this order:
--   a) put back the setting someone changed (the existing approach: default concurrency);
--   b) add the alternate best approach for real peaks: let the warehouse add a second cluster when
--      queries queue (scale OUT), still at XSMALL.



/* STEP 4: Re-run the test with a new tag:

     python 00-snowflake-platform-course/1-foundations/F02-warehouse-sizing/concurrency_test.py --connection fincore --warehouse FC_PERF_WH --n 8 --tag P05A_CFO_FIXED
*/

-- STEP 5: Before vs after
SELECT QUERY_TAG,
       COUNT(*)                                     AS QUERIES,
       ROUND(AVG(TOTAL_ELAPSED_TIME) / 1000, 1)     AS AVG_ELAPSED_S,
       ROUND(AVG(QUEUED_OVERLOAD_TIME) / 1000, 1)   AS AVG_QUEUED_S,
       ROUND(AVG(EXECUTION_TIME) / 1000, 1)         AS AVG_EXEC_S,
       MAX(CLUSTER_NUMBER)                          AS CLUSTERS_USED
FROM TABLE(FINCORE_ADMIN.INFORMATION_SCHEMA.QUERY_HISTORY_BY_WAREHOUSE(
       WAREHOUSE_NAME => 'FC_PERF_WH', RESULT_LIMIT => 10000))
WHERE QUERY_TAG IN ('P05A_CFO', 'P05A_CFO_FIXED')
GROUP BY QUERY_TAG;

-- STEP 6: Put the warehouse back to 1 cluster for the rest of the week (cost), keep the default concurrency.
ALTER WAREHOUSE FC_PERF_WH SET MAX_CLUSTER_COUNT = 1;

-- Then run 03_prove.sql
