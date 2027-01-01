/* =====================================================================================================
   PERFORMANCE WEEK · 00_week_setup.sql
   -----------------------------------------------------------------------------------------------------
   Run once, top to bottom, before P05a. About 10-15 minutes, about 0.5 credit.
   Needs: Foundations finished (or fast-forwarded): F01 (seed data), F03 (sorted TRANSACTIONS), F08 (roles).

   Creates:
     FC_PERF_WH                      XS measurement warehouse (only this week's labs run on it)
     AR_WH_PERF                      access role for it (USAGE, OPERATE, MONITOR, MODIFY) -> FR_DATA_ENGINEER
     FINCORE_RAW.PERF_LAB            sandbox schema owned by FR_DATA_ENGINEER
       TXN                           zero-copy clone of the 100M-row date-sorted TRANSACTIONS
       TXN_2025                      2025 only (~33M rows), date-sorted, plus TXN_REFERENCE (text) and META (VARIANT)
       ACCOUNTS, BRANCHES, LOANS, CUSTOMERS   clones of the source dimensions
       FRAUD_ALERTS                  500 alerts with string keys (used in P05b and the clinic)
       RISK_BAND()                   a row-by-row Python UDF (an anti-pattern you will replace in P05b)
     FINCORE_ADMIN.OPS
       PERF_EVIDENCE                 every measurement you take this week lands here
       MEASURE_QUERY(label, sql)     run a query, record its numbers
       PERF_COMPARE(before, after)   same result? less work? -> PASS / FAIL
       PERF_COMPARE_LOG              every verdict (prove scripts read it instead of re-running slow queries)
   ===================================================================================================== */


/* =====================================================================================================
   1. Warehouse and access (platform roles)
   -----------------------------------------------------------------------------------------------------
   NOTE: MODIFY lets engineers resize the warehouse, change concurrency and enable Query Acceleration.
   That's right for a tuning sandbox. On a real platform only the platform team holds MODIFY on shared
   warehouses (you'll write that rule in A01).
   ===================================================================================================== */
USE ROLE USERADMIN;
CREATE ROLE IF NOT EXISTS AR_WH_PERF COMMENT = 'Performance week: use and tune FC_PERF_WH';

USE ROLE SECURITYADMIN;
GRANT ROLE AR_WH_PERF TO ROLE FR_DATA_ENGINEER;

USE ROLE SYSADMIN;
CREATE WAREHOUSE IF NOT EXISTS FC_PERF_WH
  WAREHOUSE_SIZE      = 'XSMALL'
  AUTO_SUSPEND        = 60
  AUTO_RESUME         = TRUE
  INITIALLY_SUSPENDED = TRUE
  MIN_CLUSTER_COUNT   = 1
  MAX_CLUSTER_COUNT   = 1
  SCALING_POLICY      = 'STANDARD'
  COMMENT = 'Performance week measurement warehouse (P05a-P05f). Owner: platform. Cost centre: training';
GRANT USAGE, OPERATE, MONITOR, MODIFY ON WAREHOUSE FC_PERF_WH TO ROLE AR_WH_PERF;

-- Resource monitor and ACCOUNT_USAGE access need ACCOUNTADMIN
USE ROLE ACCOUNTADMIN;
ALTER WAREHOUSE FC_PERF_WH SET RESOURCE_MONITOR = FC_MONTHLY_RM;
-- Query history, query attribution and serverless cost views in SNOWFLAKE.ACCOUNT_USAGE.
-- VERIFY: which of the two database roles covers which view can change; granting both is the safe option.
GRANT DATABASE ROLE SNOWFLAKE.GOVERNANCE_VIEWER TO ROLE FR_DATA_ENGINEER;
GRANT DATABASE ROLE SNOWFLAKE.USAGE_VIEWER      TO ROLE FR_DATA_ENGINEER;


/* =====================================================================================================
   2. Sandbox schema owned by FR_DATA_ENGINEER
   -----------------------------------------------------------------------------------------------------
   NOTE: the schema owner can add Search Optimization, create materialized views and set clustering
   keys. F08 gave FR_DATA_ENGINEER CREATE TABLE/VIEW but not those, on purpose.
   ===================================================================================================== */
USE ROLE SYSADMIN;
CREATE SCHEMA IF NOT EXISTS FINCORE_RAW.PERF_LAB COMMENT = 'Performance week sandbox (P05a-P05f)';
GRANT OWNERSHIP ON SCHEMA FINCORE_RAW.PERF_LAB TO ROLE FR_DATA_ENGINEER COPY CURRENT GRANTS;


/* =====================================================================================================
   3. Data
   ===================================================================================================== */
USE ROLE FR_DATA_ENGINEER;
USE WAREHOUSE FC_PERF_WH;
USE SCHEMA FINCORE_RAW.PERF_LAB;

-- Zero-copy clones: instant, no extra storage until something changes
CREATE OR REPLACE TABLE TXN       CLONE FINCORE_RAW.CORE_BANKING.TRANSACTIONS;
CREATE OR REPLACE TABLE ACCOUNTS  CLONE FINCORE_SRC.CORE_BANKING.ACCOUNTS;
CREATE OR REPLACE TABLE BRANCHES  CLONE FINCORE_SRC.CORE_BANKING.BRANCHES;
CREATE OR REPLACE TABLE LOANS     CLONE FINCORE_SRC.CORE_BANKING.LOANS;
CREATE OR REPLACE TABLE CUSTOMERS CLONE FINCORE_SRC.CORE_BANKING.CUSTOMERS;

-- TXN_2025: one year, date-sorted, with two columns fraud searches on.
--   TXN_REFERENCE  e.g. 'UPI/0000012345678/SWIGGY'   (substring search)
--   META           {"device":{"id":"DEV0123456","os":"ANDROID"},"ip_country":"IN"}   (VARIANT search)
ALTER WAREHOUSE FC_PERF_WH SET WAREHOUSE_SIZE = 'MEDIUM';   -- one-off sort of 33M rows; back to XS below

CREATE OR REPLACE TABLE TXN_2025 AS
SELECT t.*,
       t.CHANNEL || '/' || LPAD(t.TXN_ID::STRING, 13, '0') || '/' ||
       ARRAY_CONSTRUCT('SWIGGY','ZOMATO','AMAZON','FLIPKART','IRCTC',
                       'UBER','OLA','BIGBASKET','MYNTRA','PAYTM')[MOD(t.TXN_ID, 10)::INT]::STRING AS TXN_REFERENCE,
       OBJECT_CONSTRUCT(
         'device', OBJECT_CONSTRUCT(
                     'id', 'DEV' || LPAD(MOD(t.ACCOUNT_ID * 7919, 2000000)::STRING, 7, '0'),
                     'os', IFF(MOD(t.ACCOUNT_ID, 3) = 0, 'IOS', 'ANDROID')),
         'ip_country', 'IN')                                                              AS META
FROM FINCORE_RAW.CORE_BANKING.TRANSACTIONS t
WHERE t.TXN_DATE BETWEEN '2025-01-01' AND '2025-12-31'
ORDER BY t.TXN_DATE, t.ACCOUNT_ID;

-- Known "needles" so every lab and prove script can use fixed literal values
UPDATE TXN_2025
SET TXN_REFERENCE = 'UPI/FRAUD0000042/MULE'
WHERE TXN_ID = (SELECT MIN(TXN_ID) FROM TXN_2025 WHERE TXN_DATE = '2025-07-15');

UPDATE TXN_2025
SET META = OBJECT_INSERT(META, 'device', OBJECT_CONSTRUCT('id', 'DEVX4242', 'os', 'ANDROID'), TRUE)
WHERE ACCOUNT_ID = 424242;

ALTER WAREHOUSE FC_PERF_WH SET WAREHOUSE_SIZE = 'XSMALL';

-- FRAUD_ALERTS: keys stored as strings, the way a vendor feed often sends them.
-- 500 alerts on 5 dates + 20 device-only alerts with no account (NULL key).
CREATE OR REPLACE TABLE FRAUD_ALERTS AS
SELECT ROW_NUMBER() OVER (ORDER BY TXN_DATE, ACCOUNT_ID)  AS ALERT_ID,
       LPAD(ACCOUNT_ID::STRING, 9, '0')                   AS ACCOUNT_REF,
       TO_VARCHAR(TXN_DATE, 'YYYY-MM-DD')                 AS ALERT_DATE,
       'HIGH_VALUE_UPI'                                   AS RULE_NAME
FROM (SELECT DISTINCT ACCOUNT_ID, TXN_DATE
      FROM TXN
      WHERE TXN_DATE IN ('2025-03-03','2025-05-19','2025-08-08','2025-11-11','2026-02-14')
        AND CHANNEL = 'UPI' AND AMOUNT > 45000
      LIMIT 500);

INSERT INTO FRAUD_ALERTS (ALERT_ID, ACCOUNT_REF, ALERT_DATE, RULE_NAME)
SELECT 100000 + SEQ4(), NULL, '2025-08-08', 'DEVICE_ONLY'
FROM TABLE(GENERATOR(ROWCOUNT => 20));

-- The row-by-row UDF someone wrote "because Python is easier to read". P05b replaces its use.
CREATE OR REPLACE FUNCTION RISK_BAND(AMOUNT NUMBER(18,2), CHANNEL STRING, MCC STRING)
RETURNS STRING
LANGUAGE PYTHON
RUNTIME_VERSION = '3.11'
HANDLER = 'band'
AS
$$
def band(amount, channel, mcc):
    if amount >= 40000 and channel in ('ONLINE', 'UPI'):
        return 'HIGH'
    if amount >= 40000 or mcc in ('TRAVEL', 'ELECTRONICS'):
        return 'MEDIUM'
    return 'LOW'
$$;


/* =====================================================================================================
   4. The measuring toolkit (used every day this week)
   -----------------------------------------------------------------------------------------------------
   MEASURE_QUERY('label', $$<query, no trailing semicolon>$$)
     Runs the query with the result cache off, then records into PERF_EVIDENCE:
     elapsed ms, partitions scanned/total, MB scanned, MB spilled (local/remote), rows returned,
     warehouse and size. Re-running a label adds a new row; comparisons use the latest one.

   PERF_COMPARE('before_label', 'after_label')
     Re-runs both stored queries wrapped in HASH_AGG(*) to check they return the same rows,
     then compares the work done. PASS = same result AND (MB scanned or elapsed down by 50%+)
     AND no remote spill after.
     NOTE: HASH_AGG(*) ignores row order but not data types: FLOAT 1 and NUMBER 1 hash differently.
   ===================================================================================================== */
CREATE TABLE IF NOT EXISTS FINCORE_ADMIN.OPS.PERF_EVIDENCE (
  LABEL              STRING,
  QUERY_ID           STRING,
  QUERY_TEXT         STRING,
  RUN_AT             TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP(),
  WAREHOUSE_NAME     STRING,
  WAREHOUSE_SIZE     STRING,
  ELAPSED_MS         NUMBER,
  PARTITIONS_SCANNED NUMBER,
  PARTITIONS_TOTAL   NUMBER,
  PCT_SCANNED        NUMBER(6,2),
  MB_SCANNED         NUMBER(18,2),
  MB_SPILLED_LOCAL   NUMBER(18,2),
  MB_SPILLED_REMOTE  NUMBER(18,2),
  ROWS_OUT           NUMBER
) COMMENT = 'Performance week evidence: one row per measured run';

CREATE TABLE IF NOT EXISTS FINCORE_ADMIN.OPS.PERF_COMPARE_LOG (
  COMPARED_AT             TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP(),
  BEFORE_LABEL            STRING,
  AFTER_LABEL             STRING,
  ELAPSED_MS_BEFORE       NUMBER,
  ELAPSED_MS_AFTER        NUMBER,
  MB_BEFORE               NUMBER(18,2),
  MB_AFTER                NUMBER(18,2),
  PCT_SCANNED_BEFORE      NUMBER(6,2),
  PCT_SCANNED_AFTER       NUMBER(6,2),
  MB_SPILLED_REMOTE_AFTER NUMBER(18,2),
  SAME_RESULT             BOOLEAN,
  VERDICT                 STRING
) COMMENT = 'Performance week: every PERF_COMPARE verdict (prove scripts read this instead of re-running)';

CREATE OR REPLACE PROCEDURE FINCORE_ADMIN.OPS.MEASURE_QUERY(LABEL STRING, Q STRING)
RETURNS TABLE (LABEL STRING, QUERY_ID STRING, ELAPSED_MS NUMBER, PCT_SCANNED NUMBER(6,2),
               PARTITIONS_SCANNED NUMBER, PARTITIONS_TOTAL NUMBER, MB_SCANNED NUMBER(18,2),
               MB_SPILLED_LOCAL NUMBER(18,2), MB_SPILLED_REMOTE NUMBER(18,2), ROWS_OUT NUMBER)
LANGUAGE SQL
EXECUTE AS CALLER
AS
$$
DECLARE
  qid STRING;
  t0  TIMESTAMP_LTZ;
  ms  NUMBER;
  res RESULTSET;
BEGIN
  ALTER SESSION SET USE_CACHED_RESULT = FALSE;
  t0 := CURRENT_TIMESTAMP();
  EXECUTE IMMEDIATE :Q;
  qid := SQLID;
  ms  := DATEDIFF('millisecond', :t0, CURRENT_TIMESTAMP());   -- fallback if history isn't visible yet

  INSERT INTO FINCORE_ADMIN.OPS.PERF_EVIDENCE
    (LABEL, QUERY_ID, QUERY_TEXT, WAREHOUSE_NAME, WAREHOUSE_SIZE, ELAPSED_MS, PARTITIONS_SCANNED,
     PARTITIONS_TOTAL, PCT_SCANNED, MB_SCANNED, MB_SPILLED_LOCAL, MB_SPILLED_REMOTE, ROWS_OUT)
  WITH s AS (
    SELECT SUM(IFF(OPERATOR_TYPE = 'TableScan', OPERATOR_STATISTICS:pruning:partitions_scanned::NUMBER, 0)) AS PS,
           SUM(IFF(OPERATOR_TYPE = 'TableScan', OPERATOR_STATISTICS:pruning:partitions_total::NUMBER, 0))   AS PT,
           SUM(IFF(OPERATOR_TYPE = 'TableScan', OPERATOR_STATISTICS:io:bytes_scanned::NUMBER, 0))           AS BS,
           SUM(COALESCE(OPERATOR_STATISTICS:spilling:bytes_spilled_local_storage::NUMBER, 0))              AS SL,
           SUM(COALESCE(OPERATOR_STATISTICS:spilling:bytes_spilled_remote_storage::NUMBER, 0))             AS SR,
           MAX(IFF(OPERATOR_TYPE = 'Result', OPERATOR_STATISTICS:output_rows::NUMBER, NULL))               AS RO
    FROM TABLE(GET_QUERY_OPERATOR_STATS(:qid))
  ),
  h AS (
    SELECT TOTAL_ELAPSED_TIME, WAREHOUSE_NAME, WAREHOUSE_SIZE
    FROM TABLE(FINCORE_ADMIN.INFORMATION_SCHEMA.QUERY_HISTORY_BY_SESSION(RESULT_LIMIT => 1000))
    WHERE QUERY_ID = :qid
  )
  SELECT :LABEL, :qid, :Q, h.WAREHOUSE_NAME, h.WAREHOUSE_SIZE,
         COALESCE(h.TOTAL_ELAPSED_TIME, :ms),
         s.PS, s.PT, ROUND(100 * s.PS / NULLIF(s.PT, 0), 2),
         ROUND(s.BS / 1048576, 2), ROUND(s.SL / 1048576, 2), ROUND(s.SR / 1048576, 2), s.RO
  FROM s LEFT JOIN h ON TRUE;

  res := (SELECT LABEL, QUERY_ID, ELAPSED_MS, PCT_SCANNED, PARTITIONS_SCANNED, PARTITIONS_TOTAL,
                 MB_SCANNED, MB_SPILLED_LOCAL, MB_SPILLED_REMOTE, ROWS_OUT
          FROM FINCORE_ADMIN.OPS.PERF_EVIDENCE WHERE QUERY_ID = :qid);
  RETURN TABLE(res);
END;
$$;

CREATE OR REPLACE PROCEDURE FINCORE_ADMIN.OPS.PERF_COMPARE(BEFORE_LABEL STRING, AFTER_LABEL STRING)
RETURNS TABLE (BEFORE_LABEL STRING, AFTER_LABEL STRING, ELAPSED_MS_BEFORE NUMBER, ELAPSED_MS_AFTER NUMBER,
               MB_BEFORE NUMBER(18,2), MB_AFTER NUMBER(18,2), PCT_SCANNED_BEFORE NUMBER(6,2),
               PCT_SCANNED_AFTER NUMBER(6,2), MB_SPILLED_REMOTE_AFTER NUMBER(18,2),
               SAME_RESULT BOOLEAN, VERDICT STRING)
LANGUAGE SQL
EXECUTE AS CALLER
AS
$$
DECLARE
  qb STRING; qa STRING; hb NUMBER; ha NUMBER; qid STRING; stmt STRING;
  res RESULTSET;
BEGIN
  ALTER SESSION SET USE_CACHED_RESULT = FALSE;
  SELECT QUERY_TEXT INTO :qb FROM FINCORE_ADMIN.OPS.PERF_EVIDENCE
    WHERE LABEL = :BEFORE_LABEL ORDER BY RUN_AT DESC LIMIT 1;
  SELECT QUERY_TEXT INTO :qa FROM FINCORE_ADMIN.OPS.PERF_EVIDENCE
    WHERE LABEL = :AFTER_LABEL ORDER BY RUN_AT DESC LIMIT 1;

  stmt := 'SELECT HASH_AGG(*) AS H FROM (' || qb || ')';
  EXECUTE IMMEDIATE :stmt;
  qid := SQLID;
  SELECT H INTO :hb FROM TABLE(RESULT_SCAN(:qid));
  stmt := 'SELECT HASH_AGG(*) AS H FROM (' || qa || ')';
  EXECUTE IMMEDIATE :stmt;
  qid := SQLID;
  SELECT H INTO :ha FROM TABLE(RESULT_SCAN(:qid));

  INSERT INTO FINCORE_ADMIN.OPS.PERF_COMPARE_LOG
    (BEFORE_LABEL, AFTER_LABEL, ELAPSED_MS_BEFORE, ELAPSED_MS_AFTER, MB_BEFORE, MB_AFTER,
     PCT_SCANNED_BEFORE, PCT_SCANNED_AFTER, MB_SPILLED_REMOTE_AFTER, SAME_RESULT, VERDICT)
  WITH b AS (SELECT * FROM FINCORE_ADMIN.OPS.PERF_EVIDENCE WHERE LABEL = :BEFORE_LABEL
             QUALIFY ROW_NUMBER() OVER (ORDER BY RUN_AT DESC) = 1),
       a AS (SELECT * FROM FINCORE_ADMIN.OPS.PERF_EVIDENCE WHERE LABEL = :AFTER_LABEL
             QUALIFY ROW_NUMBER() OVER (ORDER BY RUN_AT DESC) = 1)
  SELECT b.LABEL, a.LABEL, b.ELAPSED_MS, a.ELAPSED_MS, b.MB_SCANNED, a.MB_SCANNED,
         b.PCT_SCANNED, a.PCT_SCANNED, a.MB_SPILLED_REMOTE,
         (:hb = :ha),
         CASE WHEN :hb <> :ha                                         THEN 'FAIL: results differ'
              WHEN a.MB_SPILLED_REMOTE > 0                            THEN 'FAIL: still spills to remote storage'
              WHEN a.MB_SCANNED <= 0.5 * b.MB_SCANNED
                OR a.ELAPSED_MS <= 0.5 * b.ELAPSED_MS                 THEN 'PASS'
              ELSE 'NOT ENOUGH: same result, but less than 50% saving' END
  FROM b CROSS JOIN a;

  res := (SELECT BEFORE_LABEL, AFTER_LABEL, ELAPSED_MS_BEFORE, ELAPSED_MS_AFTER, MB_BEFORE, MB_AFTER,
                 PCT_SCANNED_BEFORE, PCT_SCANNED_AFTER, MB_SPILLED_REMOTE_AFTER, SAME_RESULT, VERDICT
          FROM FINCORE_ADMIN.OPS.PERF_COMPARE_LOG
          WHERE BEFORE_LABEL = :BEFORE_LABEL AND AFTER_LABEL = :AFTER_LABEL
          ORDER BY COMPARED_AT DESC LIMIT 1);
  RETURN TABLE(res);
END;
$$;


/* =====================================================================================================
   5. Check
   ===================================================================================================== */
SELECT 'TXN' AS T, COUNT(*) AS N FROM FINCORE_RAW.PERF_LAB.TXN UNION ALL
SELECT 'TXN_2025',     COUNT(*) FROM FINCORE_RAW.PERF_LAB.TXN_2025 UNION ALL
SELECT 'ACCOUNTS',     COUNT(*) FROM FINCORE_RAW.PERF_LAB.ACCOUNTS UNION ALL
SELECT 'BRANCHES',     COUNT(*) FROM FINCORE_RAW.PERF_LAB.BRANCHES UNION ALL
SELECT 'LOANS',        COUNT(*) FROM FINCORE_RAW.PERF_LAB.LOANS UNION ALL
SELECT 'CUSTOMERS',    COUNT(*) FROM FINCORE_RAW.PERF_LAB.CUSTOMERS UNION ALL
SELECT 'FRAUD_ALERTS', COUNT(*) FROM FINCORE_RAW.PERF_LAB.FRAUD_ALERTS;
-- Expect: TXN >= 100M, TXN_2025 ~33M, ACCOUNTS 1.5M, BRANCHES 200, LOANS 300k, CUSTOMERS 1M, FRAUD_ALERTS 520

-- Smoke test of the toolkit (should show PCT_SCANNED well under 5%)
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('SETUP_SMOKE',
  $$SELECT COUNT(*), SUM(AMOUNT) FROM FINCORE_RAW.PERF_LAB.TXN WHERE TXN_DATE = '2025-06-15'$$);
