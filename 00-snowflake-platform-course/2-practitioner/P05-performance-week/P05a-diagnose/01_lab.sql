/* =====================================================================================================
   P05a · 01_lab.sql : Diagnose: find the worst queries and read the Query Profile
   ===================================================================================================== */
USE ROLE FR_DATA_ENGINEER;
USE WAREHOUSE FC_PERF_WH;
USE SCHEMA FINCORE_RAW.PERF_LAB;
ALTER SESSION SET USE_CACHED_RESULT = FALSE;


/* =====================================================================================================
   SECTION 1: A realistic workload (about 6-8 minutes on XS)
   -----------------------------------------------------------------------------------------------------
   Five queries the way FinCore's teams wrote them. Each is tagged so you can find it again.
   Don't fix anything yet. Just run them. (You will fix W2-W5 in P05b.)
   ===================================================================================================== */
ALTER SESSION SET QUERY_TAG = 'P05A_W1';
-- W1 Daily totals for one day (a healthy query, for comparison)
SELECT CHANNEL, COUNT(*) AS TXNS, SUM(AMOUNT) AS AMT
FROM FINCORE_RAW.PERF_LAB.TXN WHERE TXN_DATE = '2025-06-15'
GROUP BY CHANNEL;

ALTER SESSION SET QUERY_TAG = 'P05A_W2';
-- W2 June totals, month written as a string
SELECT CHANNEL, SUM(AMOUNT) AS AMT
FROM FINCORE_RAW.PERF_LAB.TXN WHERE TO_CHAR(TXN_DATE, 'YYYYMM') = '202506'
GROUP BY CHANNEL;

ALTER SESSION SET QUERY_TAG = 'P05A_W3';
-- W3 Transactions vs loan book per branch for one day (someone added DISTINCT "because the numbers were too big")
SELECT a.BRANCH_ID, COUNT(DISTINCT t.TXN_ID) AS TXNS, COUNT(DISTINCT l.LOAN_ID) AS LOANS
FROM FINCORE_RAW.PERF_LAB.TXN t
JOIN FINCORE_RAW.PERF_LAB.ACCOUNTS a ON a.ACCOUNT_ID = t.ACCOUNT_ID
JOIN FINCORE_RAW.PERF_LAB.LOANS    l ON l.BRANCH_ID  = a.BRANCH_ID
WHERE t.TXN_DATE = '2025-03-14'
GROUP BY a.BRANCH_ID;

ALTER SESSION SET QUERY_TAG = 'P05A_W4';
-- W4 Last transaction per account in Q4 2025
SELECT ACCOUNT_ID, TXN_ID, TXN_TS, AMOUNT
FROM (SELECT t.*, ROW_NUMBER() OVER (PARTITION BY ACCOUNT_ID ORDER BY TXN_TS DESC, TXN_ID DESC) AS RN
      FROM FINCORE_RAW.PERF_LAB.TXN t WHERE TXN_DATE BETWEEN '2025-10-01' AND '2025-12-31')
WHERE RN = 1;

ALTER SESSION SET QUERY_TAG = 'P05A_W5';
-- W5 Transactions behind each fraud alert (keys arrive as strings)
SELECT f.ALERT_ID, COUNT(t.TXN_ID) AS TXNS, SUM(t.AMOUNT) AS AMT
FROM FINCORE_RAW.PERF_LAB.FRAUD_ALERTS f
JOIN FINCORE_RAW.PERF_LAB.TXN t
  ON TO_VARCHAR(t.TXN_DATE, 'YYYY-MM-DD') = f.ALERT_DATE
 AND LPAD(t.ACCOUNT_ID::STRING, 9, '0')   = f.ACCOUNT_REF
GROUP BY f.ALERT_ID;

ALTER SESSION UNSET QUERY_TAG;


/* =====================================================================================================
   SECTION 2: The top-N report
   -----------------------------------------------------------------------------------------------------
   2a. Immediate, one warehouse: INFORMATION_SCHEMA (needs MONITOR on the warehouse, which AR_WH_PERF has).
   ===================================================================================================== */
SELECT QUERY_ID, QUERY_TAG, WAREHOUSE_SIZE,
       ROUND(TOTAL_ELAPSED_TIME / 1000, 1)                   AS ELAPSED_S,
       ROUND(EXECUTION_TIME / 1000, 1)                       AS EXEC_S,
       LEFT(QUERY_TEXT, 80)                                  AS QUERY_START
FROM TABLE(FINCORE_ADMIN.INFORMATION_SCHEMA.QUERY_HISTORY_BY_WAREHOUSE(
       WAREHOUSE_NAME       => 'FC_PERF_WH',
       END_TIME_RANGE_START => DATEADD('hour', -24, CURRENT_TIMESTAMP()),   -- in the function: faster than filtering after
       RESULT_LIMIT         => 10000))
WHERE QUERY_TYPE = 'SELECT'
ORDER BY TOTAL_ELAPSED_TIME DESC
LIMIT 10;

-- YOUR TURN 1: extend the query above with these columns, and keep the top 10 by elapsed time:
--   PCT_SCANNED      (partitions scanned / partitions total, as a percentage)
--   GB_SCANNED
--   GB_SPILL_LOCAL, GB_SPILL_REMOTE
--   QUEUED_S         (overload + provisioning + repair queue time, in seconds)
--   COMPILE_S
--   Watch out: this INFORMATION_SCHEMA function has no partition or spill columns. Get those by joining
--   SNOWFLAKE.ACCOUNT_USAGE.QUERY_HISTORY on QUERY_ID (up to ~45 min delay) or per query from
--   GET_QUERY_OPERATOR_STATS (what DIAGNOSE does in section 5).



/* -----------------------------------------------------------------------------------------------------
   2b. Account-wide, by pattern: ACCOUNT_USAGE (up to 45 min delay; attribution up to 8 h).
   QUERY_PARAMETERIZED_HASH is the same for queries that differ only in literal values, so 2,000 runs of
   one dashboard tile become one row.
   ----------------------------------------------------------------------------------------------------- */
CREATE OR REPLACE VIEW FINCORE_ADMIN.OPS.V_TOP_QUERY_PATTERNS_7D
COMMENT = 'P05a: worst query patterns in the last 7 days, account-wide'
AS
SELECT q.QUERY_PARAMETERIZED_HASH,
       ANY_VALUE(LEFT(q.QUERY_TEXT, 200))                             AS SAMPLE_TEXT,
       ANY_VALUE(q.WAREHOUSE_NAME)                                    AS A_WAREHOUSE,
       ANY_VALUE(q.USER_NAME)                                         AS A_USER,
       ANY_VALUE(q.QUERY_TAG)                                         AS A_TAG,
       COUNT(*)                                                       AS RUNS,
       ROUND(SUM(q.TOTAL_ELAPSED_TIME) / 1000 / 60, 1)                AS TOTAL_MIN,
       ROUND(AVG(q.TOTAL_ELAPSED_TIME) / 1000, 1)                     AS AVG_S,
       ROUND(APPROX_PERCENTILE(q.TOTAL_ELAPSED_TIME, 0.95) / 1000, 1) AS P95_S,
       ROUND(SUM(q.BYTES_SCANNED) / POWER(1024, 3), 1)                AS GB_SCANNED,
       ROUND(SUM(q.BYTES_SPILLED_TO_REMOTE_STORAGE) / POWER(1024, 3), 2) AS GB_SPILL_REMOTE,
       ROUND(SUM(q.QUEUED_OVERLOAD_TIME) / 1000 / 60, 1)              AS QUEUED_MIN
       -- YOUR TURN 2 (part 1): add CREDITS = total compute credits attributed to this pattern
FROM SNOWFLAKE.ACCOUNT_USAGE.QUERY_HISTORY q
-- YOUR TURN 2 (part 2): LEFT JOIN SNOWFLAKE.ACCOUNT_USAGE.QUERY_ATTRIBUTION_HISTORY on QUERY_ID
WHERE q.START_TIME >= DATEADD('day', -7, CURRENT_TIMESTAMP())
  AND q.EXECUTION_STATUS = 'SUCCESS'
  AND q.WAREHOUSE_NAME IS NOT NULL
GROUP BY q.QUERY_PARAMETERIZED_HASH;

-- Worst 10 by total time (switch to ORDER BY CREDITS DESC once YOUR TURN 2 is done)
SELECT * FROM FINCORE_ADMIN.OPS.V_TOP_QUERY_PATTERNS_7D ORDER BY TOTAL_MIN DESC LIMIT 10;
-- Today's workload may not be there yet (45 min delay). That's normal: re-run this at the end of the day.


/* =====================================================================================================
   SECTION 3: Read the Query Profile
   -----------------------------------------------------------------------------------------------------
   3a. Get W3's query id, open it in Snowsight (Monitoring > Query History > the query > Query Profile).
       Look for: the most expensive node, rows going IN vs OUT of each Join, "Bytes spilled", "Partitions scanned".
   ===================================================================================================== */
SELECT QUERY_TAG, QUERY_ID
FROM TABLE(FINCORE_ADMIN.INFORMATION_SCHEMA.QUERY_HISTORY_BY_WAREHOUSE(
       WAREHOUSE_NAME => 'FC_PERF_WH', RESULT_LIMIT => 10000))
WHERE QUERY_TAG LIKE 'P05A_W%' AND EXECUTION_STATUS = 'SUCCESS'
QUALIFY ROW_NUMBER() OVER (PARTITION BY QUERY_TAG ORDER BY START_TIME DESC) = 1
ORDER BY QUERY_TAG;

-- Paste W3's id here so the next statements can use it
SET W3 = '<paste W3 query id>';

-- 3b. The same profile, as rows. Every number in the Snowsight graph is in OPERATOR_STATISTICS.
--     overall_percentage is stored as a fraction (0-1). VERIFY on your account and adjust the * 100 if needed.
SELECT OPERATOR_ID, PARENT_OPERATORS, OPERATOR_TYPE,
       ROUND(100 * EXECUTION_TIME_BREAKDOWN:overall_percentage::FLOAT, 1)  AS PCT_OF_TIME,
       OPERATOR_STATISTICS:input_rows::NUMBER                              AS ROWS_IN,
       OPERATOR_STATISTICS:output_rows::NUMBER                             AS ROWS_OUT,
       OPERATOR_STATISTICS:spilling:bytes_spilled_local_storage::NUMBER    AS SPILL_LOCAL,
       OPERATOR_STATISTICS:pruning:partitions_scanned::NUMBER              AS PART_SCANNED,
       OPERATOR_STATISTICS:pruning:partitions_total::NUMBER                AS PART_TOTAL,
       OPERATOR_ATTRIBUTES                                                 AS DETAILS
FROM TABLE(GET_QUERY_OPERATOR_STATS($W3))
ORDER BY PCT_OF_TIME DESC NULLS LAST;

-- 3c. The "row explosion" check: how many times bigger is each join's output than its input?
SELECT OPERATOR_ID,
       OPERATOR_ATTRIBUTES:equality_join_condition::STRING                 AS JOIN_ON,
       OPERATOR_STATISTICS:input_rows::NUMBER                              AS ROWS_IN,
       OPERATOR_STATISTICS:output_rows::NUMBER                             AS ROWS_OUT,
       ROUND(ROWS_OUT / NULLIF(ROWS_IN, 0), 1)                             AS EXPLOSION
FROM TABLE(GET_QUERY_OPERATOR_STATS($W3))
WHERE OPERATOR_TYPE = 'Join';
-- Question for the lesson worksheet: which join explodes, and why does COUNT(DISTINCT) hide the bug instead of fixing it?


/* =====================================================================================================
   SECTION 4: EXPLAIN vs what really happened
   -----------------------------------------------------------------------------------------------------
   EXPLAIN compiles the query without running it. Useful before an expensive run, but it only knows pruning
   that can be decided at compile time.
   ===================================================================================================== */
-- W5 as written (expression join)
EXPLAIN USING TABULAR
SELECT f.ALERT_ID, COUNT(t.TXN_ID), SUM(t.AMOUNT)
FROM FINCORE_RAW.PERF_LAB.FRAUD_ALERTS f JOIN FINCORE_RAW.PERF_LAB.TXN t
  ON TO_VARCHAR(t.TXN_DATE, 'YYYY-MM-DD') = f.ALERT_DATE AND LPAD(t.ACCOUNT_ID::STRING, 9, '0') = f.ACCOUNT_REF
GROUP BY f.ALERT_ID;

-- W5 with plain column joins (you will measure this properly in P05b)
EXPLAIN USING TABULAR
SELECT f.ALERT_ID, COUNT(t.TXN_ID), SUM(t.AMOUNT)
FROM FINCORE_RAW.PERF_LAB.FRAUD_ALERTS f JOIN FINCORE_RAW.PERF_LAB.TXN t
  ON t.TXN_DATE = TO_DATE(f.ALERT_DATE) AND t.ACCOUNT_ID = TO_NUMBER(f.ACCOUNT_REF)
GROUP BY f.ALERT_ID;
-- In both plans, the GlobalStats row shows partitionsAssigned = partitionsTotal: at compile time Snowflake
-- doesn't know which dates are in FRAUD_ALERTS. Run the second one and look at its profile: the TXN scan
-- reads only a handful of partitions. That's runtime (join) pruning, and EXPLAIN can't show it.


/* =====================================================================================================
   SECTION 5: DIAGNOSE: one verdict for any query id
   -----------------------------------------------------------------------------------------------------
   The procedure collects the numbers. YOUR TURN 3: replace the VERDICT expression (marked TODO) with a
   CASE that names the bottleneck. Check the groups in this order, because the first match wins:
     queued -> remote spill -> row explosion -> no pruning -> local spill -> compilation -> "no obvious problem".
   Pick sensible thresholds and write them in the lesson worksheet.
   ===================================================================================================== */
CREATE OR REPLACE PROCEDURE FINCORE_ADMIN.OPS.DIAGNOSE(QID STRING)
RETURNS TABLE (QUERY_ID STRING, WAREHOUSE_SIZE STRING, ELAPSED_S NUMBER(10,1), QUEUED_S NUMBER(10,1),
               COMPILE_S NUMBER(10,1), PCT_SCANNED NUMBER(6,2), PARTITIONS_TOTAL NUMBER,
               GB_SPILL_LOCAL NUMBER(10,2), GB_SPILL_REMOTE NUMBER(10,2), JOIN_EXPLOSION NUMBER(14,1),
               TOP_OPERATOR STRING, VERDICT STRING)
LANGUAGE SQL
EXECUTE AS CALLER
AS
$$
DECLARE
  res RESULTSET;
BEGIN
  res := (
    WITH h AS (
      SELECT QUERY_ID, WAREHOUSE_SIZE,
             TOTAL_ELAPSED_TIME / 1000                                                      AS ELAPSED_S,
             (QUEUED_OVERLOAD_TIME + QUEUED_PROVISIONING_TIME + QUEUED_REPAIR_TIME) / 1000   AS QUEUED_S,
             COMPILATION_TIME / 1000                                                        AS COMPILE_S
      FROM TABLE(FINCORE_ADMIN.INFORMATION_SCHEMA.QUERY_HISTORY(     -- -6 days: -7 is rejected as "more than 7 days ago"
             END_TIME_RANGE_START => DATEADD('day', -6, CURRENT_TIMESTAMP()), RESULT_LIMIT => 10000))
      WHERE QUERY_ID = :QID
    ),
    o AS (SELECT OPERATOR_TYPE, OPERATOR_STATISTICS, EXECUTION_TIME_BREAKDOWN
          FROM TABLE(GET_QUERY_OPERATOR_STATS(:QID))),
    -- Partitions and spill are not in the INFORMATION_SCHEMA history function: take them from the profile
    s AS (SELECT SUM(OPERATOR_STATISTICS:pruning:partitions_scanned::NUMBER)                  AS PARTITIONS_SCANNED,
                 SUM(OPERATOR_STATISTICS:pruning:partitions_total::NUMBER)                    AS PARTITIONS_TOTAL,
                 COALESCE(SUM(OPERATOR_STATISTICS:spilling:bytes_spilled_local_storage::NUMBER), 0)  / POWER(1024, 3) AS GB_SPILL_LOCAL,
                 COALESCE(SUM(OPERATOR_STATISTICS:spilling:bytes_spilled_remote_storage::NUMBER), 0) / POWER(1024, 3) AS GB_SPILL_REMOTE
          FROM o),
    j AS (SELECT MAX(OPERATOR_STATISTICS:output_rows::NUMBER
                     / NULLIF(OPERATOR_STATISTICS:input_rows::NUMBER, 0))                   AS JOIN_EXPLOSION
          FROM o WHERE OPERATOR_TYPE = 'Join'),
    t AS (SELECT OPERATOR_TYPE || ' (' ||
                 ROUND(100 * EXECUTION_TIME_BREAKDOWN:overall_percentage::FLOAT, 0) || '%)' AS TOP_OPERATOR
          FROM o
          QUALIFY ROW_NUMBER() OVER (ORDER BY EXECUTION_TIME_BREAKDOWN:overall_percentage::FLOAT DESC NULLS LAST) = 1),
    m AS (SELECT h.*, s.PARTITIONS_SCANNED, s.PARTITIONS_TOTAL, s.GB_SPILL_LOCAL, s.GB_SPILL_REMOTE,
                 ROUND(100 * s.PARTITIONS_SCANNED / NULLIF(s.PARTITIONS_TOTAL, 0), 2) AS PCT_SCANNED,
                 j.JOIN_EXPLOSION, t.TOP_OPERATOR
          FROM h CROSS JOIN s CROSS JOIN j LEFT JOIN t ON TRUE)
    SELECT QUERY_ID, WAREHOUSE_SIZE, ROUND(ELAPSED_S, 1), ROUND(QUEUED_S, 1), ROUND(COMPILE_S, 1),
           PCT_SCANNED, PARTITIONS_TOTAL, ROUND(GB_SPILL_LOCAL, 2), ROUND(GB_SPILL_REMOTE, 2),
           ROUND(JOIN_EXPLOSION, 1), TOP_OPERATOR,
           'TODO' AS VERDICT          -- YOUR TURN 3: replace 'TODO' with your CASE expression
    FROM m
  );
  RETURN TABLE(res);
END;
$$;

-- Run it on each workload query (paste the ids from section 3a)
CALL FINCORE_ADMIN.OPS.DIAGNOSE('<W1 id>');
CALL FINCORE_ADMIN.OPS.DIAGNOSE('<W2 id>');
CALL FINCORE_ADMIN.OPS.DIAGNOSE($W3);
CALL FINCORE_ADMIN.OPS.DIAGNOSE('<W4 id>');
CALL FINCORE_ADMIN.OPS.DIAGNOSE('<W5 id>');
-- Write each verdict in the lesson worksheet table, plus your own one-line explanation.

ALTER SESSION UNSET USE_CACHED_RESULT;
-- Next: 02_break_fix.sql
