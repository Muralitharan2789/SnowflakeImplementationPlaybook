/* P05b solutions: try first, then compare. */

-- Same role as the lab: objects created here must be owned by FR_DATA_ENGINEER, never ACCOUNTADMIN.
USE ROLE FR_DATA_ENGINEER;
USE WAREHOUSE FC_PERF_WH;

/* ===== Skip Test answers =====
   1. TO_CHAR on TXN_DATE hides the column from min/max pruning: full scan. Use a plain range:
      TXN_DATE >= '2025-06-01' AND TXN_DATE < '2025-07-01'.
   2. Joining transactions to loans on BRANCH_ID multiplies rows (each txn x every loan in its branch); DISTINCT
      hides it. Aggregate each side to BRANCH_ID first, then join 200 rows to 200 rows.
   3. Four scans + a de-duplicating UNION. One pass: CASE for the group, GROUP BY GROUPING SETS ((grp), ()).
      (And UNION ALL whenever the branches can't overlap: UNION adds a sort/dedupe for nothing.)
   4. Converting the big table's column stops runtime join pruning and costs a function call per row.
      Convert the small side instead: ON t.TXN_DATE = TO_DATE(f.ALERT_DATE).
   5. A condition on the right-hand table in WHERE removes the rows where the right side is NULL: the
      LEFT JOIN quietly becomes an INNER JOIN. Unmatched left rows disappear. Put the condition in ON.
*/

-- ===== YOUR TURN 1: Q1 aggregate each side to the join grain first =====
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05B_Q1_AFTER', $$
WITH tx AS (
  SELECT a.BRANCH_ID, COUNT(*) AS TXNS
  FROM FINCORE_RAW.PERF_LAB.TXN t
  JOIN FINCORE_RAW.PERF_LAB.ACCOUNTS a ON a.ACCOUNT_ID = t.ACCOUNT_ID
  WHERE t.TXN_DATE = '2025-03-14'
  GROUP BY a.BRANCH_ID
),
ln AS (
  SELECT BRANCH_ID, COUNT(*) AS LOANS
  FROM FINCORE_RAW.PERF_LAB.LOANS
  GROUP BY BRANCH_ID
)
SELECT tx.BRANCH_ID, tx.TXNS, ln.LOANS
FROM tx JOIN ln ON ln.BRANCH_ID = tx.BRANCH_ID
$$);
-- COUNT(*) = COUNT(DISTINCT TXN_ID) here because TXN_ID is unique. Typical: 30-120 s -> 2-5 s on XS.
-- It also beats the original on MEDIUM, at a quarter of the price per hour.

-- ===== YOUR TURN 2: Q2 =====
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05B_Q2_AFTER', $$
SELECT CHANNEL, SUM(AMOUNT) AS AMT
FROM FINCORE_RAW.PERF_LAB.TXN
WHERE TXN_DATE >= '2025-06-01' AND TXN_DATE < '2025-07-01'
GROUP BY CHANNEL
$$);
-- PCT_SCANNED ~100% -> ~3%.

-- ===== YOUR TURN 3a: Q3 with QUALIFY =====
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05B_Q3_QUALIFY', $$
SELECT ACCOUNT_ID, TXN_ID, TXN_TS, AMOUNT
FROM FINCORE_RAW.PERF_LAB.TXN
WHERE TXN_DATE BETWEEN '2025-10-01' AND '2025-12-31'
QUALIFY ROW_NUMBER() OVER (PARTITION BY ACCOUNT_ID ORDER BY TXN_TS DESC, TXN_ID DESC) = 1
$$);
-- Usually "NOT ENOUGH": the optimizer already dropped the unused columns of t.* in the original.
-- QUALIFY is cleaner to read, not faster. That's the lesson.

-- ===== YOUR TURN 3b: Q3 with MAX_BY =====
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05B_Q3_AFTER', $$
SELECT ACCOUNT_ID,
       MAX_BY(TXN_ID, K) AS TXN_ID,
       MAX_BY(TXN_TS, K) AS TXN_TS,
       MAX_BY(AMOUNT, K) AS AMOUNT
FROM (SELECT ACCOUNT_ID, TXN_ID, TXN_TS, AMOUNT,
             DATE_PART(EPOCH_SECOND, TXN_TS) * 10000000000000 + TXN_ID AS K
      FROM FINCORE_RAW.PERF_LAB.TXN
      WHERE TXN_DATE BETWEEN '2025-10-01' AND '2025-12-31')
GROUP BY ACCOUNT_ID
$$);
-- A hash aggregate instead of a full sort per partition: less memory, usually no spill.
-- If your verdict says NOT ENOUGH with the same result, look at spill and elapsed on a second run:
-- this is the one rewrite whose gain depends most on warehouse memory.

-- ===== YOUR TURN 4: Q4 =====
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05B_Q4_AFTER', $$
SELECT COALESCE(GRP, 'ALL') AS CHANNEL_GROUP, COUNT(*) AS TXNS, SUM(AMOUNT) AS AMT
FROM (SELECT CASE WHEN CHANNEL IN ('ATM','POS')     THEN 'CARD'
                  WHEN CHANNEL IN ('ONLINE','UPI')  THEN 'DIGITAL'
                  ELSE 'BRANCH' END AS GRP,
             AMOUNT
      FROM FINCORE_RAW.PERF_LAB.TXN
      WHERE TXN_DATE BETWEEN '2025-01-01' AND '2025-12-31')
GROUP BY GROUPING SETS ((GRP), ())
$$);
-- MB scanned drops ~4x. (Safe because GRP is never NULL, so the only NULL GRP row is the grand total.)

-- ===== YOUR TURN 5: Q5 =====
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05B_Q5_AFTER', $$
SELECT f.ALERT_ID, COUNT(t.TXN_ID) AS TXNS, SUM(t.AMOUNT) AS AMT
FROM FINCORE_RAW.PERF_LAB.FRAUD_ALERTS f
JOIN FINCORE_RAW.PERF_LAB.TXN t
  ON t.TXN_DATE   = TO_DATE(f.ALERT_DATE)
 AND t.ACCOUNT_ID = TO_NUMBER(f.ACCOUNT_REF)
GROUP BY f.ALERT_ID
$$);
-- PCT_SCANNED ~100% -> ~1% (5 dates). Real fix: load FRAUD_ALERTS with proper DATE/NUMBER types (P01/P03).

-- ===== YOUR TURN 6: Q6 =====
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05B_Q6_AFTER', $$
SELECT CASE WHEN AMOUNT >= 40000 AND CHANNEL IN ('ONLINE','UPI')                  THEN 'HIGH'
            WHEN AMOUNT >= 40000 OR MERCHANT_CATEGORY IN ('TRAVEL','ELECTRONICS') THEN 'MEDIUM'
            ELSE 'LOW' END AS BAND,
       COUNT(*) AS TXNS, SUM(AMOUNT) AS AMT
FROM FINCORE_RAW.PERF_LAB.TXN
WHERE TXN_DATE BETWEEN '2025-03-01' AND '2025-03-31'
GROUP BY 1
$$);
-- Same MB scanned, elapsed drops 5-20x: no Python sandbox, no row-by-row calls.
-- If logic must be reused, a SQL UDF (LANGUAGE SQL) is inlined by the optimizer; Python is for what SQL can't do.

-- ===== Break/fix =====
-- YOUR TURN 1: which alerts differ?
SELECT 'ORIGINAL' AS V, f.RULE_NAME, COUNT(DISTINCT f.ALERT_ID) AS ALERTS
FROM FINCORE_RAW.PERF_LAB.FRAUD_ALERTS f GROUP BY 2
UNION ALL
SELECT 'PR', f.RULE_NAME, COUNT(DISTINCT f.ALERT_ID)
FROM FINCORE_RAW.PERF_LAB.FRAUD_ALERTS f
LEFT JOIN FINCORE_RAW.PERF_LAB.TXN t ON t.TXN_DATE = TO_DATE(f.ALERT_DATE)
WHERE t.ACCOUNT_ID = TO_NUMBER(f.ACCOUNT_REF)
GROUP BY 2;
-- The 20 DEVICE_ONLY alerts are missing from the PR: TO_NUMBER(NULL) never equals anything, and the
-- WHERE clause throws those rows away.

-- YOUR TURN 2: "A WHERE condition on the right-hand table of a LEFT JOIN turns it into an INNER JOIN."

-- YOUR TURN 3
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05B_BF_FIXED', $$
SELECT f.ALERT_ID, f.RULE_NAME, COUNT(t.TXN_ID) AS TXNS
FROM FINCORE_RAW.PERF_LAB.FRAUD_ALERTS f
LEFT JOIN FINCORE_RAW.PERF_LAB.TXN t
  ON t.TXN_DATE   = TO_DATE(f.ALERT_DATE)
 AND t.ACCOUNT_ID = TO_NUMBER(f.ACCOUNT_REF)
GROUP BY f.ALERT_ID, f.RULE_NAME
$$);
-- TXN is the non-preserved side, so runtime pruning on its dates is still allowed: fast AND correct.
-- PR review rule for the checklist: every performance PR must show PERF_COMPARE output with SAME_RESULT = TRUE.
