/* P05a solutions: try first, then compare. */

-- Same role as the lab: objects created here must be owned by FR_DATA_ENGINEER, never ACCOUNTADMIN.
USE ROLE FR_DATA_ENGINEER;
USE WAREHOUSE FC_PERF_WH;

/* ===== Skip Test answers =====
   1. See YOUR TURN 1 below (INFORMATION_SCHEMA.QUERY_HISTORY_BY_WAREHOUSE, last 24 h, ORDER BY elapsed, LIMIT 10).
   2. QUERY_PARAMETERIZED_HASH (literals replaced by placeholders). QUERY_HASH changes with every literal.
   3. Row explosion in the join (900M out of 3M in): a many-to-many join on a non-unique key. Fix the join keys,
      or aggregate each side to the join grain before joining. Not a pruning or size problem.
   4. The profile is right. EXPLAIN shows compile-time pruning only; the 2% comes from runtime join pruning
      (the filter values come from the other side of a join and are known only while the query runs).
   5. It's a queue problem: 3 min 40 s waiting, 30 s running. Fix capacity for concurrency:
        ALTER WAREHOUSE <wh> SET MIN_CLUSTER_COUNT = 1 MAX_CLUSTER_COUNT = 3 SCALING_POLICY = 'STANDARD';
      (or move that workload to its own warehouse, or check MAX_CONCURRENCY_LEVEL).
      A bigger size makes each query run faster but more queries still have to wait for a slot; you pay 2x per
      step for a small gain in waiting time.
*/

-- ===== YOUR TURN 1 =====
SELECT QUERY_ID, QUERY_TAG, WAREHOUSE_SIZE,
       ROUND(TOTAL_ELAPSED_TIME / 1000, 1)                                                       AS ELAPSED_S,
       ROUND(EXECUTION_TIME / 1000, 1)                                                           AS EXEC_S,
       ROUND((QUEUED_OVERLOAD_TIME + QUEUED_PROVISIONING_TIME + QUEUED_REPAIR_TIME) / 1000, 1)   AS QUEUED_S,
       ROUND(COMPILATION_TIME / 1000, 1)                                                         AS COMPILE_S,
       ROUND(100 * PARTITIONS_SCANNED / NULLIF(PARTITIONS_TOTAL, 0), 1)                          AS PCT_SCANNED,
       ROUND(BYTES_SCANNED / POWER(1024, 3), 2)                                                  AS GB_SCANNED,
       ROUND(BYTES_SPILLED_TO_LOCAL_STORAGE  / POWER(1024, 3), 2)                                AS GB_SPILL_LOCAL,
       ROUND(BYTES_SPILLED_TO_REMOTE_STORAGE / POWER(1024, 3), 2)                                AS GB_SPILL_REMOTE,
       LEFT(QUERY_TEXT, 80)                                                                      AS QUERY_START
FROM TABLE(FINCORE_ADMIN.INFORMATION_SCHEMA.QUERY_HISTORY_BY_WAREHOUSE(
       WAREHOUSE_NAME => 'FC_PERF_WH', RESULT_LIMIT => 10000))
WHERE START_TIME > DATEADD('hour', -24, CURRENT_TIMESTAMP())
  AND QUERY_TYPE = 'SELECT'
ORDER BY TOTAL_ELAPSED_TIME DESC
LIMIT 10;

-- ===== YOUR TURN 2 =====
-- Add to the SELECT list:   ROUND(SUM(COALESCE(a.CREDITS_ATTRIBUTED_COMPUTE, 0)), 3) AS CREDITS
-- Add after FROM:           LEFT JOIN SNOWFLAKE.ACCOUNT_USAGE.QUERY_ATTRIBUTION_HISTORY a ON a.QUERY_ID = q.QUERY_ID
-- Full view: see 90_fast_forward.sql. Then: SELECT * FROM FINCORE_ADMIN.OPS.V_TOP_QUERY_PATTERNS_7D ORDER BY CREDITS DESC LIMIT 10;
-- Note: attribution excludes idle warehouse time. Idle cost shows up in WAREHOUSE_METERING_HISTORY minus
-- the attributed sum; that gap is often the cheapest win (auto-suspend, F02).

-- ===== YOUR TURN 3 =====
-- The CASE expression: see 90_fast_forward.sql. Typical W1-W5 verdicts on XS:
--   W1 NO OBVIOUS PROBLEM (tiny, well pruned)          W2 NO PRUNING (string conversion of TXN_DATE)
--   W3 ROW EXPLOSION (LOANS joined on BRANCH_ID)        W4 LOCAL SPILL or NO OBVIOUS PROBLEM (8M-row window sort)
--   W5 NO PRUNING (expression join stops runtime pruning; full scan of TXN)
-- Your thresholds may differ. What matters is the order: capacity first, then data volume problems.

-- ===== Break/fix =====
-- YOUR TURN 1 (would MEDIUM fix it?)
--   Broken run, typical: EXEC_S ~10-20 s each, QUEUED_S growing 0, 15, 30 ... ~100 s for the 8th query.
--   MEDIUM makes EXEC_S ~4x shorter at best, so the last query still waits for 7 others in a single slot:
--   less waiting, but 4x the price, and the cause is untouched.

-- YOUR TURN 2 (why does it queue?)
SHOW PARAMETERS LIKE 'MAX_CONCURRENCY_LEVEL' IN WAREHOUSE FC_PERF_WH;   -- value 1: one query at a time

-- YOUR TURN 3
ALTER WAREHOUSE FC_PERF_WH UNSET MAX_CONCURRENCY_LEVEL;                  -- a) back to the default of 8
ALTER WAREHOUSE FC_PERF_WH SET MIN_CLUSTER_COUNT = 1 MAX_CLUSTER_COUNT = 2 SCALING_POLICY = 'STANDARD';  -- b) scale out

/* When each approach wins (goes into the replacement decision matrix)
   Existing approach, scale UP (bigger size):   one query is too slow on its own: large scans, spill,
                                                 heavy joins. Elapsed time drops roughly with size.
   Alternate approach, scale OUT (more clusters): many queries at once, each fine on its own. Queue time
                                                 drops; you pay only while extra clusters run.
   Neither: the query itself is wrong (no pruning, explosion). Rewrite first (P05b).
*/
