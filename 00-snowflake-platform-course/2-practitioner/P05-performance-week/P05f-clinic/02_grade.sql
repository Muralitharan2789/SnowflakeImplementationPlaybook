/* =====================================================================================================
   P05f · 02_grade.sql : don't open this before the 90 minutes are up (it contains the expected causes)
   -----------------------------------------------------------------------------------------------------
   Measures every case before and after with MEASURE_QUERY, compares with PERF_COMPARE, and scores:
     1 point: right cause | 1 point: fix PASSES (same result, 50%+ less work, no remote spill)
     C10 (already fine): 2 points for cause NONE and no fix.
   Takes about 15 minutes on XS (the slow versions really run).
   ===================================================================================================== */
USE ROLE FR_DATA_ENGINEER;
USE WAREHOUSE FC_PERF_WH;

CREATE OR REPLACE PROCEDURE FINCORE_ADMIN.OPS.GRADE_CLINIC()
RETURNS TABLE (CASE_ID STRING, YOUR_CAUSE STRING, EXPECTED_CAUSE STRING, CAUSE_POINT INT,
               SAME_RESULT BOOLEAN, VERDICT STRING, FIX_POINT INT, NOTE STRING)
LANGUAGE SQL
EXECUTE AS CALLER
AS
$$
DECLARE
  c1 CURSOR FOR
    SELECT k.CASE_ID, k.SLOW_SQL, a.CAUSE, a.FIX_SQL
    FROM FINCORE_ADMIN.OPS.CLINIC_CASES k
    LEFT JOIN FINCORE_ADMIN.OPS.CLINIC_ANSWERS a ON a.CASE_ID = k.CASE_ID
    ORDER BY k.CASE_ID;
  run_id STRING DEFAULT TO_VARCHAR(CURRENT_TIMESTAMP(), 'YYYYMMDDHH24MISS');
  lb STRING; la STRING; cid STRING; qs STRING; qf STRING; cause STRING;
  res RESULTSET;
BEGIN
  CREATE OR REPLACE TEMPORARY TABLE FINCORE_ADMIN.OPS.TMP_CLINIC_RUN (CASE_ID STRING, BEFORE_LABEL STRING, AFTER_LABEL STRING);
  FOR r IN c1 DO
    cid   := r.CASE_ID;
    qs    := r.SLOW_SQL;
    qf    := r.FIX_SQL;
    cause := UPPER(COALESCE(r.CAUSE, ''));
    -- Skip unfilled placeholders ('<...>'); a fix that errors scores 0 instead of stopping the whole grading run.
    IF (qf IS NOT NULL AND TRIM(qf) <> '' AND cause <> 'NONE'
        AND LEFT(TRIM(qf), 1) <> '<' AND LEFT(cause, 1) <> '<') THEN
      lb := 'CLINIC_' || cid || '_BEFORE_' || run_id;
      la := 'CLINIC_' || cid || '_AFTER_'  || run_id;
      BEGIN
        CALL FINCORE_ADMIN.OPS.MEASURE_QUERY(:lb, :qs);
        CALL FINCORE_ADMIN.OPS.MEASURE_QUERY(:la, :qf);
        CALL FINCORE_ADMIN.OPS.PERF_COMPARE(:lb, :la);
        INSERT INTO FINCORE_ADMIN.OPS.TMP_CLINIC_RUN VALUES (:cid, :lb, :la);
      EXCEPTION
        WHEN OTHER THEN
          NULL;   -- no PERF_COMPARE_LOG row for this case, so FIX_POINT = 0
      END;
    END IF;
  END FOR;

  res := (
    WITH expected (CASE_ID, EXPECTED_CAUSE) AS (
      SELECT * FROM VALUES
        ('C01','FUNCTION_ON_FILTER'), ('C02','EXPLOSION'),      ('C03','WINDOW_SORT'),
        ('C04','MULTI_SCAN'),         ('C05','EXPRESSION_JOIN'), ('C06','ROW_BY_ROW_UDF'),
        ('C07','POINT_LOOKUP'),       ('C08','UNION_DEDUPE'),    ('C09','NEEDLESS_DISTINCT'),
        ('C10','NONE')
    ),
    cmp AS (
      SELECT r.CASE_ID, l.SAME_RESULT, l.VERDICT
      FROM FINCORE_ADMIN.OPS.TMP_CLINIC_RUN r
      JOIN FINCORE_ADMIN.OPS.PERF_COMPARE_LOG l
        ON l.BEFORE_LABEL = r.BEFORE_LABEL AND l.AFTER_LABEL = r.AFTER_LABEL
      QUALIFY ROW_NUMBER() OVER (PARTITION BY r.CASE_ID ORDER BY l.COMPARED_AT DESC) = 1
    )
    SELECT e.CASE_ID, a.CAUSE, e.EXPECTED_CAUSE,
           IFF(UPPER(TRIM(a.CAUSE)) = e.EXPECTED_CAUSE, 1, 0) AS CAUSE_POINT,
           c.SAME_RESULT, c.VERDICT,
           CASE WHEN e.CASE_ID = 'C10'
                  THEN IFF(UPPER(TRIM(a.CAUSE)) = 'NONE' AND (a.FIX_SQL IS NULL OR TRIM(a.FIX_SQL) = ''), 1, 0)
                ELSE IFF(c.VERDICT = 'PASS', 1, 0) END AS FIX_POINT,
           a.NOTE
    FROM expected e
    LEFT JOIN FINCORE_ADMIN.OPS.CLINIC_ANSWERS a ON a.CASE_ID = e.CASE_ID
    LEFT JOIN cmp c ON c.CASE_ID = e.CASE_ID
    ORDER BY e.CASE_ID
  );
  RETURN TABLE(res);
END;
$$;

CALL FINCORE_ADMIN.OPS.GRADE_CLINIC();
CREATE OR REPLACE TABLE FINCORE_ADMIN.OPS.CLINIC_SCORE AS SELECT * FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()));

SELECT SUM(CAUSE_POINT) AS CAUSE_POINTS, SUM(FIX_POINT) AS FIX_POINTS,
       SUM(CAUSE_POINT) + SUM(FIX_POINT) AS TOTAL_OUT_OF_20,
       IFF(SUM(CAUSE_POINT) + SUM(FIX_POINT) >= 16, 'PASS', 'FAIL: review the solutions for the cases you missed') AS RESULT
FROM FINCORE_ADMIN.OPS.CLINIC_SCORE;

SELECT * FROM FINCORE_ADMIN.OPS.CLINIC_SCORE ORDER BY CASE_ID;
