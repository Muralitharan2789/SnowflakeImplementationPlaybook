/* =====================================================================================================
   P05b · 01_lab.sql : SQL rewrites: six slow reports, same XS warehouse
   -----------------------------------------------------------------------------------------------------
   For every query:  1) MEASURE_QUERY the BEFORE   2) write the AFTER (YOUR TURN)   3) PERF_COMPARE.
   Rules: no trailing semicolon inside $$ $$. Use full names (FINCORE_RAW.PERF_LAB.x) so PERF_COMPARE can
   re-run the text from any session.
   ===================================================================================================== */
USE ROLE FR_DATA_ENGINEER;
USE WAREHOUSE FC_PERF_WH;
USE SCHEMA FINCORE_RAW.PERF_LAB;


/* =====================================================================================================
   SECTION 0: The existing approach: "move it to a bigger warehouse"
   -----------------------------------------------------------------------------------------------------
   Run the slow branch report (Q1) on XS, then on MEDIUM. MEDIUM costs 4 credits/hour, XS costs 1 (Gen1 standard
   rates, used in the DECODE below; if FC_PERF_WH is Gen2, check "resource_constraint" in SHOW WAREHOUSES and use
   the Gen2 rates. MEDIUM is still 4x XS either way).
   Cost per run = elapsed_seconds / 3600 * credits_per_hour.
   ===================================================================================================== */
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05B_Q1_BEFORE', $$
SELECT a.BRANCH_ID, COUNT(DISTINCT t.TXN_ID) AS TXNS, COUNT(DISTINCT l.LOAN_ID) AS LOANS
FROM FINCORE_RAW.PERF_LAB.TXN t
JOIN FINCORE_RAW.PERF_LAB.ACCOUNTS a ON a.ACCOUNT_ID = t.ACCOUNT_ID
JOIN FINCORE_RAW.PERF_LAB.LOANS    l ON l.BRANCH_ID  = a.BRANCH_ID
WHERE t.TXN_DATE = '2025-03-14'
GROUP BY a.BRANCH_ID
$$);

ALTER WAREHOUSE FC_PERF_WH SET WAREHOUSE_SIZE = 'MEDIUM';
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05B_Q1_ON_MEDIUM', $$
SELECT a.BRANCH_ID, COUNT(DISTINCT t.TXN_ID) AS TXNS, COUNT(DISTINCT l.LOAN_ID) AS LOANS
FROM FINCORE_RAW.PERF_LAB.TXN t
JOIN FINCORE_RAW.PERF_LAB.ACCOUNTS a ON a.ACCOUNT_ID = t.ACCOUNT_ID
JOIN FINCORE_RAW.PERF_LAB.LOANS    l ON l.BRANCH_ID  = a.BRANCH_ID
WHERE t.TXN_DATE = '2025-03-14'
GROUP BY a.BRANCH_ID
$$);
ALTER WAREHOUSE FC_PERF_WH SET WAREHOUSE_SIZE = 'XSMALL';     -- don't forget this line

SELECT LABEL, WAREHOUSE_SIZE, ELAPSED_MS,
       ROUND(ELAPSED_MS / 1000 / 3600 * DECODE(WAREHOUSE_SIZE, 'X-Small', 1, 'Small', 2, 'Medium', 4, 'Large', 8), 5) AS EST_CREDITS
FROM FINCORE_ADMIN.OPS.PERF_EVIDENCE
WHERE LABEL IN ('P05B_Q1_BEFORE', 'P05B_Q1_ON_MEDIUM')
QUALIFY ROW_NUMBER() OVER (PARTITION BY LABEL ORDER BY RUN_AT DESC) = 1;
-- Faster on MEDIUM? Cheaper per run? Write both numbers in the lesson worksheet. Keep them for after Q1's rewrite.


/* =====================================================================================================
   Q1: Row explosion hidden by COUNT(DISTINCT)
   -----------------------------------------------------------------------------------------------------
   Every transaction of the day is joined to every loan of its branch (~1,500 per branch): 90k rows become
   ~135M, then DISTINCT throws almost all of them away. P05a's DIAGNOSE called it ROW EXPLOSION.
   ===================================================================================================== */
-- YOUR TURN 1: same output (BRANCH_ID, TXNS, LOANS), no explosion. Hint: what is the grain of each side?
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05B_Q1_AFTER', $$
  -- your query here
$$);
CALL FINCORE_ADMIN.OPS.PERF_COMPARE('P05B_Q1_BEFORE', 'P05B_Q1_AFTER');


/* =====================================================================================================
   Q2: A function on the filter column
   ===================================================================================================== */
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05B_Q2_BEFORE', $$
SELECT CHANNEL, SUM(AMOUNT) AS AMT
FROM FINCORE_RAW.PERF_LAB.TXN
WHERE TO_CHAR(TXN_DATE, 'YYYYMM') = '202506'
GROUP BY CHANNEL
$$);
-- YOUR TURN 2
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05B_Q2_AFTER', $$
  -- your query here
$$);
CALL FINCORE_ADMIN.OPS.PERF_COMPARE('P05B_Q2_BEFORE', 'P05B_Q2_AFTER');


/* =====================================================================================================
   Q3: A window function over millions of rows to keep one row per account
   ===================================================================================================== */
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05B_Q3_BEFORE', $$
SELECT ACCOUNT_ID, TXN_ID, TXN_TS, AMOUNT
FROM (SELECT t.*, ROW_NUMBER() OVER (PARTITION BY ACCOUNT_ID ORDER BY TXN_TS DESC, TXN_ID DESC) AS RN
      FROM FINCORE_RAW.PERF_LAB.TXN t
      WHERE TXN_DATE BETWEEN '2025-10-01' AND '2025-12-31')
WHERE RN = 1
$$);
-- YOUR TURN 3a: the same with QUALIFY. Measure it as P05B_Q3_QUALIFY and compare. Surprised?
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05B_Q3_QUALIFY', $$
  -- your query here
$$);
CALL FINCORE_ADMIN.OPS.PERF_COMPARE('P05B_Q3_BEFORE', 'P05B_Q3_QUALIFY');

-- YOUR TURN 3b: an aggregate instead of a sort. Hint: MAX_BY(column, order_key) with one numeric order key
--   that encodes "TXN_TS DESC, TXN_ID DESC" (F02 used the same trick). TXN_TS has whole seconds;
--   TXN_ID is below 10^13.
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05B_Q3_AFTER', $$
  -- your query here
$$);
CALL FINCORE_ADMIN.OPS.PERF_COMPARE('P05B_Q3_BEFORE', 'P05B_Q3_AFTER');


/* =====================================================================================================
   Q4: The same year scanned four times
   ===================================================================================================== */
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05B_Q4_BEFORE', $$
SELECT 'CARD' AS CHANNEL_GROUP, COUNT(*) AS TXNS, SUM(AMOUNT) AS AMT
FROM FINCORE_RAW.PERF_LAB.TXN WHERE TXN_DATE BETWEEN '2025-01-01' AND '2025-12-31' AND CHANNEL IN ('ATM','POS')
UNION
SELECT 'DIGITAL', COUNT(*), SUM(AMOUNT)
FROM FINCORE_RAW.PERF_LAB.TXN WHERE TXN_DATE BETWEEN '2025-01-01' AND '2025-12-31' AND CHANNEL IN ('ONLINE','UPI')
UNION
SELECT 'BRANCH', COUNT(*), SUM(AMOUNT)
FROM FINCORE_RAW.PERF_LAB.TXN WHERE TXN_DATE BETWEEN '2025-01-01' AND '2025-12-31' AND CHANNEL = 'BRANCH'
UNION
SELECT 'ALL', COUNT(*), SUM(AMOUNT)
FROM FINCORE_RAW.PERF_LAB.TXN WHERE TXN_DATE BETWEEN '2025-01-01' AND '2025-12-31'
$$);
-- YOUR TURN 4: one pass over the year. Hint: a CASE for the group, then GROUP BY GROUPING SETS.
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05B_Q4_AFTER', $$
  -- your query here
$$);
CALL FINCORE_ADMIN.OPS.PERF_COMPARE('P05B_Q4_BEFORE', 'P05B_Q4_AFTER');


/* =====================================================================================================
   Q5: Joining on expressions stops runtime pruning
   -----------------------------------------------------------------------------------------------------
   FRAUD_ALERTS has 520 rows on 5 dates. With a plain join on TXN_DATE, Snowflake reads the alert dates
   while the query runs and skips every TXN partition for other dates. Converting TXN's columns to strings
   stops that.
   ===================================================================================================== */
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05B_Q5_BEFORE', $$
SELECT f.ALERT_ID, COUNT(t.TXN_ID) AS TXNS, SUM(t.AMOUNT) AS AMT
FROM FINCORE_RAW.PERF_LAB.FRAUD_ALERTS f
JOIN FINCORE_RAW.PERF_LAB.TXN t
  ON TO_VARCHAR(t.TXN_DATE, 'YYYY-MM-DD') = f.ALERT_DATE
 AND LPAD(t.ACCOUNT_ID::STRING, 9, '0')   = f.ACCOUNT_REF
GROUP BY f.ALERT_ID
$$);
-- YOUR TURN 5: convert the small side, not the big one.
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05B_Q5_AFTER', $$
  -- your query here
$$);
CALL FINCORE_ADMIN.OPS.PERF_COMPARE('P05B_Q5_BEFORE', 'P05B_Q5_AFTER');


/* =====================================================================================================
   Q6: A row-by-row Python UDF
   ===================================================================================================== */
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05B_Q6_BEFORE', $$
SELECT FINCORE_RAW.PERF_LAB.RISK_BAND(AMOUNT, CHANNEL, MERCHANT_CATEGORY) AS BAND,
       COUNT(*) AS TXNS, SUM(AMOUNT) AS AMT
FROM FINCORE_RAW.PERF_LAB.TXN
WHERE TXN_DATE BETWEEN '2025-03-01' AND '2025-03-31'
GROUP BY 1
$$);
-- Read the UDF body first:
SELECT GET_DDL('FUNCTION', 'FINCORE_RAW.PERF_LAB.RISK_BAND(NUMBER, STRING, STRING)');
-- YOUR TURN 6: the same logic in plain SQL.
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05B_Q6_AFTER', $$
  -- your query here
$$);
CALL FINCORE_ADMIN.OPS.PERF_COMPARE('P05B_Q6_BEFORE', 'P05B_Q6_AFTER');


/* =====================================================================================================
   SUMMARY: your scoreboard (copy into the lesson worksheet)
   ===================================================================================================== */
SELECT BEFORE_LABEL, AFTER_LABEL, MB_BEFORE, MB_AFTER, ELAPSED_MS_BEFORE, ELAPSED_MS_AFTER, SAME_RESULT, VERDICT
FROM FINCORE_ADMIN.OPS.PERF_COMPARE_LOG
WHERE BEFORE_LABEL LIKE 'P05B_Q%'
QUALIFY ROW_NUMBER() OVER (PARTITION BY BEFORE_LABEL, AFTER_LABEL ORDER BY COMPARED_AT DESC) = 1
ORDER BY BEFORE_LABEL, AFTER_LABEL;

-- Back to section 0's question: Q1 rewritten on XS vs the original on MEDIUM. Which is cheaper per run?
-- Next: 02_break_fix.sql
