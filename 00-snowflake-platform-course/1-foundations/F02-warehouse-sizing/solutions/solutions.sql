/* F02 solutions: try first, then compare. */

-- Same role as the lab: objects created here must be owned by SYSADMIN, never ACCOUNTADMIN.
USE ROLE SYSADMIN;
USE WAREHOUSE FC_ADMIN_WH;

-- ===== YOUR TURN 1 =====
-- The real-time INFORMATION_SCHEMA functions have no spill columns. Spill comes from ACCOUNT_USAGE
-- (ACCOUNTADMIN or a SNOWFLAKE database role; up to ~45 min delay) or per query from GET_QUERY_OPERATOR_STATS.
-- Credit rates: 1/2/4/8 per hour are the Gen1 STANDARD rates. This account's warehouses are Gen2
-- (check "resource_constraint" in SHOW WAREHOUSES); replace them with the Gen2 rates from the current
-- Snowflake credit consumption table. The doubling per size step is the same either way.
SELECT QUERY_TAG, WAREHOUSE_SIZE,
       ROUND(TOTAL_ELAPSED_TIME / 1000, 1)                        AS ELAPSED_S,
       CASE WAREHOUSE_SIZE WHEN 'X-Small' THEN 1 WHEN 'Small' THEN 2 WHEN 'Medium' THEN 4 WHEN 'Large' THEN 8 END AS CREDITS_PER_HOUR,
       ROUND(TOTAL_ELAPSED_TIME / 1000 / 3600 * CREDITS_PER_HOUR, 5) AS EST_CREDITS
FROM TABLE(FINCORE_ADMIN.INFORMATION_SCHEMA.QUERY_HISTORY_BY_SESSION(RESULT_LIMIT => 1000))
WHERE QUERY_TAG LIKE 'F02_SIZE_%' AND QUERY_TYPE = 'SELECT'
ORDER BY START_TIME;

-- Spill per run (run as ACCOUNTADMIN; the runs may take up to ~45 min to appear)
SELECT QUERY_TAG, WAREHOUSE_SIZE,
       ROUND(BYTES_SPILLED_TO_LOCAL_STORAGE  / POWER(1024, 3), 2) AS GB_SPILL_LOCAL,
       ROUND(BYTES_SPILLED_TO_REMOTE_STORAGE / POWER(1024, 3), 2) AS GB_SPILL_REMOTE
FROM SNOWFLAKE.ACCOUNT_USAGE.QUERY_HISTORY
WHERE QUERY_TAG LIKE 'F02_SIZE_%' AND QUERY_TYPE = 'SELECT'
  AND START_TIME >= DATEADD('day', -1, CURRENT_TIMESTAMP())
ORDER BY START_TIME;
-- Ignoring the 60 s minimum is fair for a warehouse that is already running other work: the minimum
-- applies per resume, not per query. For a warehouse that wakes up just for this query, use GREATEST(ELAPSED_S, 60).
-- What you'll typically see: XS -> S roughly halves the time (about the same cost); S -> M helps less if
-- the query is not big enough to keep all nodes busy. The "right" size is the largest one where time still
-- roughly halves, or the smallest one that meets the SLA, whichever the client cares about.

-- ===== YOUR TURN 2 =====
-- Credits ≈ WALL_CLOCK_S / 3600 × credits/hour × average clusters running.
-- Usually the totals are close: 3 clusters run ~3x the rate for ~1/3 of the time. You pay about the same
-- and users wait far less. Extra cost comes from clusters staying up idle until they're shut down.

-- ===== Break/fix: why it's slow =====
SELECT QUERY_ID, QUERY_TAG, ROUND(TOTAL_ELAPSED_TIME/1000,1) AS ELAPSED_S
FROM TABLE(FINCORE_ADMIN.INFORMATION_SCHEMA.QUERY_HISTORY_BY_SESSION(RESULT_LIMIT => 1000))
WHERE QUERY_TAG LIKE 'F02_BF_%' ORDER BY START_TIME;

-- Spill and the most expensive operator, from the Query Profile of the F02_BF_WINDOW CTAS (paste its QUERY_ID)
SELECT OPERATOR_TYPE,
       ROUND(100 * EXECUTION_TIME_BREAKDOWN:overall_percentage::FLOAT, 1)                               AS PCT_OF_TIME,
       ROUND(OPERATOR_STATISTICS:spilling:bytes_spilled_local_storage::NUMBER  / POWER(1024,3), 2) AS GB_SPILL_LOCAL,
       ROUND(OPERATOR_STATISTICS:spilling:bytes_spilled_remote_storage::NUMBER / POWER(1024,3), 2) AS GB_SPILL_REMOTE
FROM TABLE(GET_QUERY_OPERATOR_STATS('<F02_BF_WINDOW query id>'))
ORDER BY PCT_OF_TIME DESC NULLS LAST;
-- Query Profile: the WindowFunction / Sort operator dominates. ROW_NUMBER over PARTITION BY needs every
-- account's rows sorted: 100M rows through a sort, which runs out of memory on XS and spills.

-- ===== Break/fix: the rewrite =====
-- One pass, hash aggregation, no sort. The ordering key combines TXN_TS and TXN_ID so ties are broken
-- exactly like the original (TXN_TS DESC, TXN_ID DESC). TXN_ID is unique, so the key is unique.
USE WAREHOUSE FC_TEST_XS;
ALTER SESSION SET USE_CACHED_RESULT = FALSE;
ALTER SESSION SET QUERY_TAG = 'F02_BF_FIXED';
CREATE OR REPLACE TRANSIENT TABLE FINCORE_ADMIN.OPS.F02_LATEST_TXN_V2 AS
WITH k AS (
  SELECT ACCOUNT_ID, TXN_ID, TXN_TS, AMOUNT,
         DATE_PART(epoch_second, TXN_TS)::NUMBER(38,0) * 1000000000000 + TXN_ID AS ORDER_KEY
  FROM FINCORE_SRC.CORE_BANKING.TRANSACTIONS
)
SELECT ACCOUNT_ID,
       MAX_BY(TXN_ID, ORDER_KEY) AS TXN_ID,
       MAX_BY(TXN_TS, ORDER_KEY) AS TXN_TS,
       MAX_BY(AMOUNT, ORDER_KEY) AS AMOUNT
FROM k
GROUP BY ACCOUNT_ID;
ALTER SESSION UNSET QUERY_TAG;
-- A simpler MAX_BY(TXN_ID, TXN_TS) is also a good answer. It can differ from V1 only when one account has two
-- transactions in the same second. Saying so out loud is the architect-level part of the answer.

-- ===== Break/fix: prove they match =====
SELECT (SELECT COUNT(*) FROM FINCORE_ADMIN.OPS.F02_LATEST_TXN_V1) AS V1_ROWS,
       (SELECT COUNT(*) FROM FINCORE_ADMIN.OPS.F02_LATEST_TXN_V2) AS V2_ROWS;
SELECT * FROM FINCORE_ADMIN.OPS.F02_LATEST_TXN_V1 EXCEPT SELECT * FROM FINCORE_ADMIN.OPS.F02_LATEST_TXN_V2;  -- 0 rows
SELECT * FROM FINCORE_ADMIN.OPS.F02_LATEST_TXN_V2 EXCEPT SELECT * FROM FINCORE_ADMIN.OPS.F02_LATEST_TXN_V1;  -- 0 rows

/* ===== Skip Test answers =====
Q1. Check (a) the Query Profile: which operator spills and whether partitions are pruned; (b) whether the
    query can be rewritten (e.g. window function -> aggregate, filter earlier, fewer columns). Options in order:
    rewrite / prune better -> size up so it fits in memory (remote spill is the most expensive) ->
    Query Acceleration for scan-heavy outliers (P05).
Q2. ALTER WAREHOUSE <wh> SET MIN_CLUSTER_COUNT = 1 MAX_CLUSTER_COUNT = 4 SCALING_POLICY = 'STANDARD';
    The 4 s query is not slow; it's queuing. STANDARD starts a new cluster as soon as queries queue (best for
    user-facing BI). ECONOMY starts one only when there's enough load to keep it busy about 6 minutes
    (saves credits, users queue more). Sizing up wouldn't fix queuing as well.
Q3. Spill is only in ACCOUNT_USAGE (the INFORMATION_SCHEMA functions don't have it; ~45 min delay):
    SELECT WAREHOUSE_SIZE, TOTAL_ELAPSED_TIME/1000 AS ELAPSED_S,
           (QUEUED_OVERLOAD_TIME + QUEUED_PROVISIONING_TIME + QUEUED_REPAIR_TIME)/1000 AS QUEUED_S,
           BYTES_SPILLED_TO_LOCAL_STORAGE/POWER(1024,3) AS GB_LOCAL, BYTES_SPILLED_TO_REMOTE_STORAGE/POWER(1024,3) AS GB_REMOTE
    FROM SNOWFLAKE.ACCOUNT_USAGE.QUERY_HISTORY
    WHERE USER_NAME = CURRENT_USER() AND START_TIME >= DATEADD('day', -7, CURRENT_TIMESTAMP())
    ORDER BY START_TIME DESC LIMIT 20;
    (Real-time alternative without spill: TABLE(INFORMATION_SCHEMA.QUERY_HISTORY_BY_USER(...)).)
Q4. (Gen1 rates shown: 1 credit/hour for XS. Use the Gen2 rate for a Gen2 warehouse; the reasoning is the same.)
    Queries every 2 minutes with AUTO_SUSPEND = 600: the warehouse never suspends, so ~1 credit (a full
    XS hour) for 150 s of real work. With AUTO_SUSPEND = 60 it suspends ~60 s after each 5 s query, then
    resumes for the next (each resume bills at least 60 s): about 30 × 65 s ≈ 33 min, ~0.55 credits. The
    trade-off: suspending drops the warehouse's local cache (F05).
*/
