/* P05c solutions: try first, then compare. */

-- Same role as the lab: objects created here must be owned by FR_DATA_ENGINEER, never ACCOUNTADMIN.
USE ROLE FR_DATA_ENGINEER;
USE WAREHOUSE FC_PERF_WH;

/* ===== Skip Test answers =====
   1. ALTER TABLE t CLUSTER BY (TXN_DATE);      ALTER TABLE t SUSPEND RECLUSTER;   (RESUME RECLUSTER to restart;
      ALTER TABLE t DROP CLUSTERING KEY removes it.)
   2. No. If a day takes less than one micro-partition, each partition holds several days, so its ACCOUNT_ID
      min/max covers almost all accounts. A second key column helps only when one value of the first column spans
      many partitions (e.g. a 2-billion-row table where one day = 200 partitions).
   3. (TXN_DATE) best: matches the filter, moderate cardinality.
      (DATE_TRUNC('MONTH', TXN_DATE)) good and cheaper to maintain, but prunes to a month, not a day.
      (TXN_TS) works for dates too (correlated) but very high cardinality: costlier to maintain for no gain.
      (ACCOUNT_ID, TXN_DATE) wrong order for date dashboards: dates are scattered across all partitions.
      (CHANNEL) worst: 5 values, almost nothing to prune; all cost, no benefit.
   4. INFORMATION_SCHEMA.AUTOMATIC_CLUSTERING_HISTORY(DATE_RANGE_START=>..., TABLE_NAME=>'db.schema.t')
      (immediate, 14 days) or SNOWFLAKE.ACCOUNT_USAGE.AUTOMATIC_CLUSTERING_HISTORY (up to 3 h delay, 365 days).
   5. Any two of: data already arrives in key order (append-only by date) and nobody needs re-sorts;
      queries don't filter on a consistent column; the table changes so much (big frequent updates) that
      reclustering would never finish and cost a fortune; a small table (a few hundred partitions) where full
      scans are already cheap; the access path is point lookups (Search Optimization fits better).
*/

-- ===== YOUR TURN 1 (prediction check) =====
-- Typical: ~130-200 partitions for ~33M rows, 366 days -> ~0.4-0.5 partitions per day.
-- QDA on SORTED scans about the same as a whole-month query (~8%: one month of a one-year table): ACCOUNT_ID adds nothing here.

-- ===== YOUR TURN 2 =====
ALTER WAREHOUSE FC_PERF_WH SET WAREHOUSE_SIZE = 'MEDIUM';
CREATE OR REPLACE TABLE FINCORE_RAW.PERF_LAB.TXN_2024_BY_ACCT AS
SELECT * FROM FINCORE_RAW.PERF_LAB.TXN_2024_RANDOM ORDER BY ACCOUNT_ID;
ALTER WAREHOUSE FC_PERF_WH SET WAREHOUSE_SIZE = 'XSMALL';

CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05C_BYACCT_QD',
  $$SELECT COUNT(*), SUM(AMOUNT) FROM FINCORE_RAW.PERF_LAB.TXN_2024_BY_ACCT WHERE TXN_DATE = '2024-06-15'$$);
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05C_BYACCT_QA',
  $$SELECT COUNT(*), SUM(AMOUNT) FROM FINCORE_RAW.PERF_LAB.TXN_2024_BY_ACCT WHERE ACCOUNT_ID = 424242$$);
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05C_BYACCT_QDA',
  $$SELECT COUNT(*), SUM(AMOUNT) FROM FINCORE_RAW.PERF_LAB.TXN_2024_BY_ACCT
    WHERE ACCOUNT_ID = 424242 AND TXN_DATE BETWEEN '2024-06-01' AND '2024-06-30'$$);
/* Typical 3x3 (% partitions scanned):
                QD (day)   QA (account)   QDA (account+month)
   RANDOM        ~100        ~100            ~100
   SORTED date    <1         ~100             ~8
   BY_ACCT       ~100         <1              <1
   One sort order serves one access path. Keeping two sorted copies doubles storage and loads; the
   alternate for lookups is Search Optimization (P05d). */

-- ===== YOUR TURN 3 =====
ALTER WAREHOUSE FC_PERF_WH SET WAREHOUSE_SIZE = 'MEDIUM';
INSERT OVERWRITE INTO FINCORE_RAW.PERF_LAB.TXN_2024_SORTED
SELECT * FROM FINCORE_RAW.PERF_LAB.TXN_2024_SORTED ORDER BY TXN_DATE, ACCOUNT_ID;
ALTER WAREHOUSE FC_PERF_WH SET WAREHOUSE_SIZE = 'XSMALL';
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05C_SORTED_QD_REPAIRED',
  $$SELECT COUNT(*), SUM(AMOUNT) FROM FINCORE_RAW.PERF_LAB.TXN_2024_SORTED WHERE TXN_DATE = '2024-06-15'$$);
/* Cost comparison for the ADR:
   Existing (sorted rewrite): MEDIUM for ~60-120 s = 4 credits/h (Gen1 rate; use the Gen2 rate if FC_PERF_WH is Gen2) x ~0.03 h = ~0.07-0.13 credits per repair,
     on your warehouse, under your resource monitor, but someone must schedule it and it rewrites everything.
   Alternate (automatic clustering): reads AUTOMATIC_CLUSTERING_HISTORY. Often a similar or higher credit number
     for the first full clustering of random data, lower for small regular repairs, and zero operations effort.
   Rule of thumb: occasional bulk out-of-order loads -> sorted rewrite. Continuous out-of-order arrival on a big,
     frequently queried table -> clustering key. */

-- ===== Break/fix =====
-- YOUR TURN 1
SHOW TABLES IN SCHEMA FINCORE_RAW.PERF_LAB;
SELECT "name", "cluster_by", "automatic_clustering", "rows"
FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()))
WHERE "cluster_by" IS NOT NULL AND "cluster_by" <> '';

-- YOUR TURN 2
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05C_BF_ACCT_QD',
  $$SELECT COUNT(*), SUM(AMOUNT) FROM FINCORE_RAW.PERF_LAB.TXN_BF_ACCT WHERE TXN_DATE = '2024-06-15'$$);  -- ~100%
SELECT SYSTEM$CLUSTERING_INFORMATION('FINCORE_RAW.PERF_LAB.TXN_BF_CHANNEL');   -- 5 distinct values: at best 1/5 pruned
/* c) ACCOUNT_ID key: continuous reclustering on a high-cardinality key + dates destroyed for dashboards.
      CHANNEL key: if resumed, it would re-sort the table by channel, breaking date order AND billing credits
      for a key that can prune at most 80% for the rare single-channel query. */

-- YOUR TURN 3
ALTER TABLE FINCORE_RAW.PERF_LAB.TXN_BF_ACCT DROP CLUSTERING KEY;
ALTER WAREHOUSE FC_PERF_WH SET WAREHOUSE_SIZE = 'MEDIUM';
INSERT OVERWRITE INTO FINCORE_RAW.PERF_LAB.TXN_BF_ACCT
SELECT * FROM FINCORE_RAW.PERF_LAB.TXN_BF_ACCT ORDER BY TXN_DATE, ACCOUNT_ID;
ALTER WAREHOUSE FC_PERF_WH SET WAREHOUSE_SIZE = 'XSMALL';
ALTER TABLE FINCORE_RAW.PERF_LAB.TXN_BF_CHANNEL DROP CLUSTERING KEY;   -- no re-sort: it never reclustered, dates are intact
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05C_BF_ACCT_QD_FIXED',
  $$SELECT COUNT(*), SUM(AMOUNT) FROM FINCORE_RAW.PERF_LAB.TXN_BF_ACCT WHERE TXN_DATE = '2024-06-15'$$);

-- YOUR TURN 4: Search Optimization on ACCOUNT_ID (EQUALITY) on the date-clustered table: lookups prune via the
-- search access path, dates keep their sort order. That's P05d.
