/* =====================================================================================================
   F03 · 01_lab.sql : Micro-partitions and pruning
   ===================================================================================================== */
USE ROLE SYSADMIN;
USE WAREHOUSE FC_TRANSFORM_WH;
ALTER SESSION SET USE_CACHED_RESULT = FALSE;


/* =====================================================================================================
   SECTION 1: The problem, measured
   ===================================================================================================== */
-- Copy the source table exactly as it is (random order). About 1-2 min on XS.
CREATE OR REPLACE TABLE FINCORE_RAW.CORE_BANKING.TRANSACTIONS_UNSORTED AS
SELECT * FROM FINCORE_SRC.CORE_BANKING.TRANSACTIONS;

-- The fraud team's query
SELECT COUNT(*), SUM(AMOUNT)
FROM FINCORE_RAW.CORE_BANKING.TRANSACTIONS_UNSORTED
WHERE TXN_DATE = '2025-06-15';

-- How many partitions did that read? GET_QUERY_OPERATOR_STATS returns the Query Profile as rows.
SELECT OPERATOR_TYPE,
       OPERATOR_STATISTICS:pruning:partitions_scanned::INT AS PARTITIONS_SCANNED,
       OPERATOR_STATISTICS:pruning:partitions_total::INT   AS PARTITIONS_TOTAL
FROM TABLE(GET_QUERY_OPERATOR_STATS(LAST_QUERY_ID()))
WHERE OPERATOR_TYPE = 'TableScan';
-- Expect PARTITIONS_SCANNED close to PARTITIONS_TOTAL. Each day's rows are spread across every partition.


/* =====================================================================================================
   SECTION 2: A reusable measuring tool + clustering information
   -----------------------------------------------------------------------------------------------------
   NOTE: MEASURE_PRUNING runs any query you pass it and returns its partition stats. You'll reuse it in
   P05 (performance tuning). EXECUTE AS CALLER so it runs with your role and session settings.
   ===================================================================================================== */
CREATE OR REPLACE PROCEDURE FINCORE_ADMIN.OPS.MEASURE_PRUNING(Q STRING)
RETURNS TABLE (QUERY_ID STRING, PARTITIONS_SCANNED INT, PARTITIONS_TOTAL INT, PCT_SCANNED NUMBER(6,2))
LANGUAGE SQL
EXECUTE AS CALLER
AS
$$
DECLARE
  qid STRING;
  res RESULTSET;
BEGIN
  ALTER SESSION SET USE_CACHED_RESULT = FALSE;
  EXECUTE IMMEDIATE :Q;
  qid := SQLID;                        -- id of the statement just executed
  res := (
    SELECT :qid AS QUERY_ID,
           SUM(OPERATOR_STATISTICS:pruning:partitions_scanned::INT) AS PARTITIONS_SCANNED,
           SUM(OPERATOR_STATISTICS:pruning:partitions_total::INT)   AS PARTITIONS_TOTAL,
           ROUND(100 * PARTITIONS_SCANNED / NULLIF(PARTITIONS_TOTAL, 0), 2) AS PCT_SCANNED
    FROM TABLE(GET_QUERY_OPERATOR_STATS(:qid))
    WHERE OPERATOR_TYPE = 'TableScan'
  );
  RETURN TABLE(res);
END;
$$;

CALL FINCORE_ADMIN.OPS.MEASURE_PRUNING(
  $$SELECT COUNT(*), SUM(AMOUNT) FROM FINCORE_RAW.CORE_BANKING.TRANSACTIONS_UNSORTED WHERE TXN_DATE = '2025-06-15'$$);

-- How "clustered" is the table on TXN_DATE?
--   average_depth   : how many partitions overlap for a given value (1 = perfect, high = bad)
--   total_partition_count, partition_depth_histogram : the shape of the problem
SELECT PARSE_JSON(SYSTEM$CLUSTERING_INFORMATION('FINCORE_RAW.CORE_BANKING.TRANSACTIONS_UNSORTED', '(TXN_DATE)')) AS INFO;
SELECT INFO:total_partition_count::INT AS PARTITIONS,
       INFO:average_depth::FLOAT       AS AVG_DEPTH,
       INFO:average_overlaps::FLOAT    AS AVG_OVERLAPS
FROM (SELECT PARSE_JSON(SYSTEM$CLUSTERING_INFORMATION('FINCORE_RAW.CORE_BANKING.TRANSACTIONS_UNSORTED', '(TXN_DATE)')) AS INFO);


/* =====================================================================================================
   SECTION 3: Fix it at the source: load it sorted
   -----------------------------------------------------------------------------------------------------
   NOTE: Sorting 100M rows on XS spills. Resize up for this one statement, then back down. A resize takes
   effect for new queries, and you pay the bigger rate only while it runs.
   ===================================================================================================== */
ALTER WAREHOUSE FC_TRANSFORM_WH SET WAREHOUSE_SIZE = 'MEDIUM';

-- YOUR TURN 1: create FINCORE_RAW.CORE_BANKING.TRANSACTIONS (this is the table later lessons use)
--   from the SOURCE table, sorted by TXN_DATE, then ACCOUNT_ID.



ALTER WAREHOUSE FC_TRANSFORM_WH SET WAREHOUSE_SIZE = 'XSMALL';   -- don't forget this line

-- Measure the same query on the sorted table, and its clustering depth
CALL FINCORE_ADMIN.OPS.MEASURE_PRUNING(
  $$SELECT COUNT(*), SUM(AMOUNT) FROM FINCORE_RAW.CORE_BANKING.TRANSACTIONS WHERE TXN_DATE = '2025-06-15'$$);

SELECT PARSE_JSON(SYSTEM$CLUSTERING_INFORMATION('FINCORE_RAW.CORE_BANKING.TRANSACTIONS', '(TXN_DATE)')):average_depth::FLOAT AS AVG_DEPTH;


/* =====================================================================================================
   SECTION 4: Predict, then measure
   -----------------------------------------------------------------------------------------------------
   YOUR TURN 2: for each filter below, WRITE YOUR PREDICTION in the lesson worksheet table first (good / partial / none),
   then run it and record PCT_SCANNED. All run against the sorted TRANSACTIONS table.
   ===================================================================================================== */
-- F1 equality on the clustered column
CALL FINCORE_ADMIN.OPS.MEASURE_PRUNING($$SELECT SUM(AMOUNT) FROM FINCORE_RAW.CORE_BANKING.TRANSACTIONS
  WHERE TXN_DATE = '2025-06-15'$$);
-- F2 range on the clustered column
CALL FINCORE_ADMIN.OPS.MEASURE_PRUNING($$SELECT SUM(AMOUNT) FROM FINCORE_RAW.CORE_BANKING.TRANSACTIONS
  WHERE TXN_DATE BETWEEN '2025-06-01' AND '2025-06-30'$$);
-- F3 function wrapped around the column (string)
CALL FINCORE_ADMIN.OPS.MEASURE_PRUNING($$SELECT SUM(AMOUNT) FROM FINCORE_RAW.CORE_BANKING.TRANSACTIONS
  WHERE TO_CHAR(TXN_DATE, 'YYYY-MM') = '2025-06'$$);
-- F4 date-part functions
CALL FINCORE_ADMIN.OPS.MEASURE_PRUNING($$SELECT SUM(AMOUNT) FROM FINCORE_RAW.CORE_BANKING.TRANSACTIONS
  WHERE YEAR(TXN_DATE) = 2025 AND MONTH(TXN_DATE) = 6$$);
-- F5 a different column that is correlated with the sort order
CALL FINCORE_ADMIN.OPS.MEASURE_PRUNING($$SELECT SUM(AMOUNT) FROM FINCORE_RAW.CORE_BANKING.TRANSACTIONS
  WHERE TXN_TS >= '2025-06-15 00:00:00' AND TXN_TS < '2025-06-16 00:00:00'$$);
-- F6 point lookup on a column that is NOT the sort key
CALL FINCORE_ADMIN.OPS.MEASURE_PRUNING($$SELECT SUM(AMOUNT) FROM FINCORE_RAW.CORE_BANKING.TRANSACTIONS
  WHERE ACCOUNT_ID = 424242$$);
-- F7 filter arrives through a join (the date list comes from another table)
CALL FINCORE_ADMIN.OPS.MEASURE_PRUNING($$WITH d AS (SELECT '2025-06-15'::DATE AS D UNION ALL SELECT '2025-12-25'::DATE)
  SELECT SUM(t.AMOUNT) FROM FINCORE_RAW.CORE_BANKING.TRANSACTIONS t JOIN d ON t.TXN_DATE = d.D$$);

ALTER SESSION UNSET USE_CACHED_RESULT;
-- Next: 02_break_fix.sql
