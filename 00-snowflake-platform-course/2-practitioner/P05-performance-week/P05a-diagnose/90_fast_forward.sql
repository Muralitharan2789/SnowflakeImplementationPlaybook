-- P05a fast-forward: creates V_TOP_QUERY_PATTERNS_7D and DIAGNOSE (solution versions). About 1 min.
USE ROLE FR_DATA_ENGINEER;
USE WAREHOUSE FC_PERF_WH;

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
       ROUND(SUM(q.QUEUED_OVERLOAD_TIME) / 1000 / 60, 1)              AS QUEUED_MIN,
       ROUND(SUM(COALESCE(a.CREDITS_ATTRIBUTED_COMPUTE, 0)), 3)       AS CREDITS
FROM SNOWFLAKE.ACCOUNT_USAGE.QUERY_HISTORY q
LEFT JOIN SNOWFLAKE.ACCOUNT_USAGE.QUERY_ATTRIBUTION_HISTORY a
  ON a.QUERY_ID = q.QUERY_ID
WHERE q.START_TIME >= DATEADD('day', -7, CURRENT_TIMESTAMP())
  AND q.EXECUTION_STATUS = 'SUCCESS'
  AND q.WAREHOUSE_NAME IS NOT NULL
GROUP BY q.QUERY_PARAMETERIZED_HASH;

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
           CASE
             WHEN QUEUED_S > 0.5 * ELAPSED_S AND QUEUED_S > 1
               THEN 'QUEUED: the warehouse was busy. Scale out (more clusters) or split the workload; a bigger size will not stop the waiting.'
             WHEN GB_SPILL_REMOTE > 0
               THEN 'REMOTE SPILL: reduce rows before the join/sort/aggregate first (P05b); size up only if the rewrite cannot help.'
             WHEN JOIN_EXPLOSION > 10
               THEN 'ROW EXPLOSION: a join multiplies rows. Check the join keys; aggregate each side before joining (P05b).'
             WHEN PCT_SCANNED > 80 AND PARTITIONS_TOTAL > 50
               THEN 'NO PRUNING: filter is not on the sort/clustering column, is wrapped in a function (P05b/P05c), or is a point lookup (P05d).'
             WHEN GB_SPILL_LOCAL > 1
               THEN 'LOCAL SPILL: memory-heavy sort/aggregate. Rewrite first; one size up is a valid second step.'
             WHEN COMPILE_S > 0.5 * ELAPSED_S AND COMPILE_S > 1
               THEN 'COMPILATION: very complex SQL, deep view stacks or huge IN lists. Simplify or materialize.'
             ELSE 'NO OBVIOUS PROBLEM: look at the top operator. It may simply be a big job (then QAS or size, P05e).'
           END AS VERDICT
    FROM m
  );
  RETURN TABLE(res);
END;
$$;
