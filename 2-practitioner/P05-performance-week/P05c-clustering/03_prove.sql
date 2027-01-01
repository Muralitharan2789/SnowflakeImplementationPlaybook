/* =====================================================================================================
   P05c · 03_prove.sql : every row must say PASS
   If C3 fails, automatic clustering hasn't finished yet: wait 15 minutes and run again.
   ===================================================================================================== */
USE ROLE FR_DATA_ENGINEER;
USE WAREHOUSE FC_PERF_WH;

CREATE OR REPLACE TEMPORARY TABLE FINCORE_ADMIN.OPS.TMP_P05C AS
SELECT LABEL, PCT_SCANNED FROM FINCORE_ADMIN.OPS.PERF_EVIDENCE
WHERE LABEL LIKE 'P05C_%'
QUALIFY ROW_NUMBER() OVER (PARTITION BY LABEL ORDER BY RUN_AT DESC) = 1;

SHOW TABLES IN SCHEMA FINCORE_RAW.PERF_LAB;
CREATE OR REPLACE TEMPORARY TABLE FINCORE_ADMIN.OPS.TMP_P05C_T AS
SELECT "name" AS NAME, "cluster_by" AS CLUSTER_BY, "automatic_clustering" AS AUTO_CL
FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()));

SELECT 'C1 3 shapes measured on random, sorted, by-account and auto tables' AS CHECK_NAME,
       IFF((SELECT COUNT(*) FROM FINCORE_ADMIN.OPS.TMP_P05C
            WHERE LABEL IN ('P05C_RANDOM_QD','P05C_RANDOM_QA','P05C_RANDOM_QDA',
                            'P05C_SORTED_QD','P05C_SORTED_QA','P05C_SORTED_QDA',
                            'P05C_BYACCT_QD','P05C_BYACCT_QA','P05C_BYACCT_QDA',
                            'P05C_AUTO_QD','P05C_AUTO_QA','P05C_AUTO_QDA')) = 12, 'PASS', 'FAIL') AS RESULT
UNION ALL
SELECT 'C2 existing approach (sorted rewrite): one day < 5% of partitions',
       IFF((SELECT PCT_SCANNED FROM FINCORE_ADMIN.OPS.TMP_P05C WHERE LABEL = 'P05C_SORTED_QD') < 5, 'PASS', 'FAIL')
UNION ALL
SELECT 'C3 alternate approach (automatic clustering): one day < 5% of partitions',
       IFF((SELECT PCT_SCANNED FROM FINCORE_ADMIN.OPS.TMP_P05C WHERE LABEL = 'P05C_AUTO_QD') < 5, 'PASS', 'FAIL')
UNION ALL
SELECT 'C3 TXN_2024_AUTO keeps its key LINEAR(TXN_DATE) with automatic clustering ON',
       IFF((SELECT COUNT(*) FROM FINCORE_ADMIN.OPS.TMP_P05C_T
            WHERE NAME = 'TXN_2024_AUTO' AND CLUSTER_BY ILIKE '%TXN_DATE%' AND AUTO_CL = 'ON') = 1, 'PASS', 'FAIL')
UNION ALL
SELECT 'C3 late data: sorted table repaired back under 5%',
       IFF((SELECT PCT_SCANNED FROM FINCORE_ADMIN.OPS.TMP_P05C WHERE LABEL = 'P05C_SORTED_QD_REPAIRED') < 5, 'PASS', 'FAIL')
UNION ALL
SELECT 'C3 automatic clustering credits are visible for TXN_2024_AUTO',
       IFF((SELECT COUNT(*) FROM TABLE(FINCORE_RAW.INFORMATION_SCHEMA.AUTOMATIC_CLUSTERING_HISTORY(
              DATE_RANGE_START => DATEADD('day', -2, CURRENT_TIMESTAMP()),
              TABLE_NAME       => 'FINCORE_RAW.PERF_LAB.TXN_2024_AUTO'))) > 0, 'PASS', 'FAIL')
UNION ALL
SELECT 'C4 no clustering key on CHANNEL anywhere in PERF_LAB',
       IFF((SELECT COUNT(*) FROM FINCORE_ADMIN.OPS.TMP_P05C_T WHERE CLUSTER_BY ILIKE '%CHANNEL%') = 0, 'PASS', 'FAIL')
UNION ALL
SELECT 'C4 no clustering key on TXN_BF_ACCT',
       IFF((SELECT COUNT(*) FROM FINCORE_ADMIN.OPS.TMP_P05C_T
            WHERE NAME = 'TXN_BF_ACCT' AND COALESCE(CLUSTER_BY, '') <> '') = 0, 'PASS', 'FAIL')
UNION ALL
SELECT 'C4 TXN_BF_ACCT date query back under 5%',
       IFF((SELECT PCT_SCANNED FROM FINCORE_ADMIN.OPS.TMP_P05C WHERE LABEL = 'P05C_BF_ACCT_QD_FIXED') < 5, 'PASS', 'FAIL');
