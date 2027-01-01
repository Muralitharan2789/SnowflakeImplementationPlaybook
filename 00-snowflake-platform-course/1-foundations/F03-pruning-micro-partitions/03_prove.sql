/* =====================================================================================================
   F03 · 03_prove.sql : every row must say PASS
   (If you fast-forwarded instead of doing the break/fix, the "backfill applied" check will FAIL. That's expected.)
   ===================================================================================================== */
USE ROLE SYSADMIN;
USE WAREHOUSE FC_TRANSFORM_WH;

CALL FINCORE_ADMIN.OPS.MEASURE_PRUNING(
  $$SELECT SUM(AMOUNT) FROM FINCORE_RAW.CORE_BANKING.TRANSACTIONS WHERE TXN_DATE = '2025-06-15'$$);
CREATE OR REPLACE TEMPORARY TABLE FINCORE_ADMIN.OPS.TMP_F03 AS SELECT * FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()));

SELECT 'C1 TRANSACTIONS exists with >= 100M rows' AS CHECK_NAME,
       IFF((SELECT COUNT(*) FROM FINCORE_RAW.CORE_BANKING.TRANSACTIONS) >= 100000000, 'PASS', 'FAIL') AS RESULT
UNION ALL
SELECT 'C1/C3 single-day query scans < 5% of partitions',
       IFF((SELECT PCT_SCANNED FROM FINCORE_ADMIN.OPS.TMP_F03) < 5, 'PASS', 'FAIL')
UNION ALL
SELECT 'C3 backfill applied (> 110M rows)',
       IFF((SELECT COUNT(*) FROM FINCORE_RAW.CORE_BANKING.TRANSACTIONS) > 110000000, 'PASS', 'FAIL')
UNION ALL
SELECT 'C3 average clustering depth on TXN_DATE < 3',
       IFF(PARSE_JSON(SYSTEM$CLUSTERING_INFORMATION('FINCORE_RAW.CORE_BANKING.TRANSACTIONS', '(TXN_DATE)')):average_depth::FLOAT < 3,
           'PASS', 'FAIL')
UNION ALL
SELECT 'MEASURE_PRUNING helper exists (used again in P05)',
       IFF((SELECT COUNT(*) FROM FINCORE_ADMIN.INFORMATION_SCHEMA.PROCEDURES
            WHERE PROCEDURE_SCHEMA = 'OPS' AND PROCEDURE_NAME = 'MEASURE_PRUNING') >= 1, 'PASS', 'FAIL');
