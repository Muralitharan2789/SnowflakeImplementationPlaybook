/* =====================================================================================================
   P05b · 02_break_fix.sql : "faster" but wrong
   -----------------------------------------------------------------------------------------------------
   THE SITUATION
     The fraud team's alert report lists EVERY alert with how many transactions match it, including the 20
     DEVICE_ONLY alerts that have no account (they must show 0). It's slow (same expression join as Q5).
     A colleague "optimised" it and opened a pull request: "3x faster, ready to merge".

   YOUR JOB
     1. Measure both. 2. Prove whether the PR is safe to merge. 3. Write the version that is fast AND correct.
   ===================================================================================================== */
USE ROLE FR_DATA_ENGINEER;
USE WAREHOUSE FC_PERF_WH;

-- The report in production (correct, slow)
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05B_BF_ORIGINAL', $$
SELECT f.ALERT_ID, f.RULE_NAME, COUNT(t.TXN_ID) AS TXNS
FROM FINCORE_RAW.PERF_LAB.FRAUD_ALERTS f
LEFT JOIN FINCORE_RAW.PERF_LAB.TXN t
  ON TO_VARCHAR(t.TXN_DATE, 'YYYY-MM-DD') = f.ALERT_DATE
 AND LPAD(t.ACCOUNT_ID::STRING, 9, '0')   = f.ACCOUNT_REF
GROUP BY f.ALERT_ID, f.RULE_NAME
$$);

-- The colleague's pull request
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05B_BF_PR', $$
SELECT f.ALERT_ID, f.RULE_NAME, COUNT(t.TXN_ID) AS TXNS
FROM FINCORE_RAW.PERF_LAB.FRAUD_ALERTS f
LEFT JOIN FINCORE_RAW.PERF_LAB.TXN t
  ON t.TXN_DATE = TO_DATE(f.ALERT_DATE)
WHERE t.ACCOUNT_ID = TO_NUMBER(f.ACCOUNT_REF)
GROUP BY f.ALERT_ID, f.RULE_NAME
$$);

CALL FINCORE_ADMIN.OPS.PERF_COMPARE('P05B_BF_ORIGINAL', 'P05B_BF_PR');
-- Faster? Yes. Same result? Look at SAME_RESULT.

-- YOUR TURN 1: find exactly which alerts differ. (Hint: count rows per RULE_NAME in each version.)



-- YOUR TURN 2: explain in one line in the lesson worksheet why the PR changes the result.

-- YOUR TURN 3: write the version that is fast AND returns the same rows as the original.
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05B_BF_FIXED', $$
  -- your query here
$$);
CALL FINCORE_ADMIN.OPS.PERF_COMPARE('P05B_BF_ORIGINAL', 'P05B_BF_FIXED');

-- Then run 03_prove.sql
