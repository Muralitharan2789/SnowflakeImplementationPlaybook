/* P05e solutions: try first, then compare. */

-- Same role as the lab: objects created here must be owned by FR_DATA_ENGINEER, never ACCOUNTADMIN.
USE ROLE FR_DATA_ENGINEER;
USE WAREHOUSE FC_PERF_WH;

/* ===== Skip Test answers =====
   1. Run it once, then SELECT SYSTEM$ESTIMATE_QUERY_ACCELERATION('<query_id>'): it says eligible or not, and the
      estimated time per scale factor. Account-wide: SNOWFLAKE.ACCOUNT_USAGE.QUERY_ACCELERATION_ELIGIBLE.
   2. 0 = no upper limit: Snowflake may lease as much acceleration as the query can use, and bill for it.
      Choose the smallest factor where the estimated time stops dropping much (often 2-8); revisit monthly
      from QUERY_ACCELERATION_HISTORY.
   3. GET_QUERY_OPERATOR_STATS(query_id): the TableScan's OPERATOR_ATTRIBUTES:table_name shows the MV, not the base
      table (also visible in the Query Profile). Bytes scanned drop sharply.
   4. DT can: join tables; use almost any SQL (window functions, UNION, many aggregates); chain into pipelines
      (DT on DT); choose target lag. MV can: be used automatically for queries on the base table (rewrite), and
      is always current at query time. (MVs also can't be built on joins or most non-deterministic functions.)
   5. Interactive: many concurrent, simple, read-only lookups that need consistently low latency (customer apps,
      APIs, embedded dashboards) on data that changes in batches. Hybrid: the app also writes single rows
      transactionally (statuses, carts, approvals) and needs row locking, unique keys and indexes. Neither for
      ad-hoc analytics or large scans: stay on standard warehouses.
*/

-- ===== YOUR TURN 1 =====
ALTER WAREHOUSE FC_PERF_WH SET ENABLE_QUERY_ACCELERATION = TRUE QUERY_ACCELERATION_MAX_SCALE_FACTOR = 4;
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05E_QAS_ON', $$
SELECT ACCOUNT_ID, COUNT(*) AS TXNS, SUM(AMOUNT) AS AMT
FROM FINCORE_RAW.PERF_LAB.TXN
WHERE AMOUNT > 49900 AND MERCHANT_CATEGORY = 'TRAVEL'
GROUP BY ACCOUNT_ID
$$);
/* Typical: XS 40-90 s; MEDIUM ~4x faster at 4x the hourly price; XS + QAS close to MEDIUM's time, paying
   warehouse XS + QAS credits only for that query. If the estimate says ineligible, the usual reasons are: the
   query is too short, or most time is in operators QAS can't offload (joins, sorts). */

-- ===== YOUR TURN 2 =====
SET QID = (SELECT QUERY_ID FROM FINCORE_ADMIN.OPS.PERF_EVIDENCE WHERE LABEL = 'P05E_TILE_MV' ORDER BY RUN_AT DESC LIMIT 1);
SELECT OPERATOR_TYPE, OPERATOR_ATTRIBUTES:table_name::STRING AS TABLE_READ,
       OPERATOR_STATISTICS:pruning:partitions_total::INT AS PARTITIONS_TOTAL
FROM TABLE(GET_QUERY_OPERATOR_STATS($QID))
WHERE OPERATOR_TYPE = 'TableScan';
-- TABLE_READ = ...MV_DAILY_CHANNEL: the query named TXN_2025 but read the MV.

-- ===== YOUR TURN 3 =====
CREATE OR REPLACE DYNAMIC TABLE FINCORE_RAW.PERF_LAB.DT_DAILY_REGION_CHANNEL
  TARGET_LAG = '1 hour'
  WAREHOUSE  = FC_PERF_WH
  REFRESH_MODE = AUTO
  COMMENT = 'P05e: daily totals per region and channel (alternate approach: the MV cannot join)'
AS
SELECT t.TXN_DATE, b.REGION, t.CHANNEL, COUNT(*) AS TXNS, SUM(t.AMOUNT) AS AMT
FROM FINCORE_RAW.PERF_LAB.TXN_2025 t
JOIN FINCORE_RAW.PERF_LAB.ACCOUNTS a ON a.ACCOUNT_ID = t.ACCOUNT_ID
JOIN FINCORE_RAW.PERF_LAB.BRANCHES b ON b.BRANCH_ID  = a.BRANCH_ID
GROUP BY 1, 2, 3;
-- Expect refresh_mode = INCREMENTAL (inner joins + COUNT/SUM are incrementally maintainable).
-- If it says FULL, read refresh_mode_reason: something in the SQL can't be maintained incrementally.

-- ===== YOUR TURN 4 (decision lines for the matrix) =====
/* Interactive (alternate) when: hundreds of concurrent, simple lookups with strict p95 targets, read-mostly
     data refreshed in batches; you'd otherwise keep a multi-cluster warehouse running all day for it.
   Standard multi-cluster (existing) when: query shapes vary, joins/aggregations are heavy, concurrency is
     moderate or bursty, or the feature isn't available in your region.
   Hybrid (design-only) when: the same app writes rows transactionally and needs locks/indexes. */

-- ===== Break/fix =====
-- YOUR TURN 1
SHOW WAREHOUSES LIKE 'FC_PERF_WH';   -- enable_query_acceleration = true, query_acceleration_max_scale_factor = 0 (unlimited)
-- YOUR TURN 2
SET QAS_QID = (SELECT QUERY_ID FROM FINCORE_ADMIN.OPS.PERF_EVIDENCE WHERE LABEL = 'P05E_QAS_OFF' ORDER BY RUN_AT DESC LIMIT 1);
SELECT PARSE_JSON(SYSTEM$ESTIMATE_QUERY_ACCELERATION($QAS_QID)):estimatedQueryTimes AS TIMES_PER_FACTOR;
ALTER WAREHOUSE FC_PERF_WH SET QUERY_ACCELERATION_MAX_SCALE_FACTOR = 4;   -- or the knee of YOUR curve
-- YOUR TURN 3
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05E_BF_QAS_CAPPED', $$
SELECT ACCOUNT_ID, COUNT(*) AS TXNS, SUM(AMOUNT) AS AMT
FROM FINCORE_RAW.PERF_LAB.TXN
WHERE AMOUNT > 49900 AND MERCHANT_CATEGORY = 'TRAVEL'
GROUP BY ACCOUNT_ID
$$);
CALL FINCORE_ADMIN.OPS.PERF_COMPARE('P05E_QAS_OFF', 'P05E_BF_QAS_CAPPED');
-- YOUR TURN 4: e.g. "QAS only on ad-hoc/ETL warehouses (not BI), platform team enables it, max factor 4 unless
--   an ADR says otherwise, finance reviews ACCOUNT_USAGE.QUERY_ACCELERATION_HISTORY monthly with a budget alert (P06)."
