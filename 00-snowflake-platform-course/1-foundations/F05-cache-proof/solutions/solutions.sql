/* F05 solutions: try first, then compare. */

-- Same role as the lab: objects created here must be owned by SYSADMIN, never ACCOUNTADMIN.
USE ROLE SYSADMIN;
USE WAREHOUSE FC_TRANSFORM_WH;

/* ===== YOUR TURN 1: what you should see (check your own measurements!) =====
   A. Different whitespace / case  -> usually NO reuse: the query text must match. BI tools that generate
                                      identical SQL benefit; people typing by hand don't.
   B. Different role               -> reuse is allowed only if the role has the privileges; measure it and record it.
   C. Row inserted in between      -> NO reuse: the table changed, so the cached result is stale.
   D. CURRENT_TIMESTAMP()          -> NO reuse: evaluated at execution time.
   E. CURRENT_DATE()               -> reuse on the second run: Snowflake documents CURRENT_DATE() as an
                                      exception to the "runtime function" rule.
*/
-- The five tagged tests 03_prove.sql looks for (tags F05_VAR_A..E). Run the original query once before each
-- test so it's freshly cached, then read BYTES_SCANNED for each tag (0 = reused).
USE WAREHOUSE FC_BI_WH;
ALTER SESSION SET USE_CACHED_RESULT = TRUE;

-- A. extra spaces and lower-case keywords
SELECT CHANNEL, MERCHANT_CATEGORY, COUNT(*) AS N, SUM(AMOUNT) AS TOTAL FROM FINCORE_ADMIN.OPS.F05_TXN_2025 GROUP BY 1, 2 ORDER BY 1, 2;
ALTER SESSION SET QUERY_TAG = 'F05_VAR_A';
select   CHANNEL, MERCHANT_CATEGORY,  count(*) as N, sum(AMOUNT) as TOTAL
from     FINCORE_ADMIN.OPS.F05_TXN_2025   group by 1, 2 order by 1, 2;

-- B. same query as ACCOUNTADMIN (then back to SYSADMIN for the rest of the lab)
ALTER SESSION UNSET QUERY_TAG;
SELECT CHANNEL, MERCHANT_CATEGORY, COUNT(*) AS N, SUM(AMOUNT) AS TOTAL FROM FINCORE_ADMIN.OPS.F05_TXN_2025 GROUP BY 1, 2 ORDER BY 1, 2;
USE ROLE ACCOUNTADMIN;
ALTER SESSION SET QUERY_TAG = 'F05_VAR_B';
SELECT CHANNEL, MERCHANT_CATEGORY, COUNT(*) AS N, SUM(AMOUNT) AS TOTAL FROM FINCORE_ADMIN.OPS.F05_TXN_2025 GROUP BY 1, 2 ORDER BY 1, 2;
USE ROLE SYSADMIN;

-- C. insert one row, then the original query again
ALTER SESSION UNSET QUERY_TAG;
SELECT CHANNEL, MERCHANT_CATEGORY, COUNT(*) AS N, SUM(AMOUNT) AS TOTAL FROM FINCORE_ADMIN.OPS.F05_TXN_2025 GROUP BY 1, 2 ORDER BY 1, 2;
INSERT INTO FINCORE_ADMIN.OPS.F05_TXN_2025 SELECT * FROM FINCORE_ADMIN.OPS.F05_TXN_2025 LIMIT 1;
ALTER SESSION SET QUERY_TAG = 'F05_VAR_C';
SELECT CHANNEL, MERCHANT_CATEGORY, COUNT(*) AS N, SUM(AMOUNT) AS TOTAL FROM FINCORE_ADMIN.OPS.F05_TXN_2025 GROUP BY 1, 2 ORDER BY 1, 2;

-- D. CURRENT_TIMESTAMP() filter (run it twice; the tagged run is the second)
ALTER SESSION UNSET QUERY_TAG;
SELECT CHANNEL, MERCHANT_CATEGORY, COUNT(*) AS N, SUM(AMOUNT) AS TOTAL FROM FINCORE_ADMIN.OPS.F05_TXN_2025
WHERE TXN_TS <= CURRENT_TIMESTAMP() GROUP BY 1, 2 ORDER BY 1, 2;
ALTER SESSION SET QUERY_TAG = 'F05_VAR_D';
SELECT CHANNEL, MERCHANT_CATEGORY, COUNT(*) AS N, SUM(AMOUNT) AS TOTAL FROM FINCORE_ADMIN.OPS.F05_TXN_2025
WHERE TXN_TS <= CURRENT_TIMESTAMP() GROUP BY 1, 2 ORDER BY 1, 2;

-- E. CURRENT_DATE() filter (run it twice; the tagged run is the second)
ALTER SESSION UNSET QUERY_TAG;
SELECT CHANNEL, MERCHANT_CATEGORY, COUNT(*) AS N, SUM(AMOUNT) AS TOTAL FROM FINCORE_ADMIN.OPS.F05_TXN_2025
WHERE TXN_DATE <= CURRENT_DATE() GROUP BY 1, 2 ORDER BY 1, 2;
ALTER SESSION SET QUERY_TAG = 'F05_VAR_E';
SELECT CHANNEL, MERCHANT_CATEGORY, COUNT(*) AS N, SUM(AMOUNT) AS TOTAL FROM FINCORE_ADMIN.OPS.F05_TXN_2025
WHERE TXN_DATE <= CURRENT_DATE() GROUP BY 1, 2 ORDER BY 1, 2;
ALTER SESSION UNSET QUERY_TAG;

SELECT QUERY_TAG, BYTES_SCANNED, ROUND(TOTAL_ELAPSED_TIME / 1000, 2) AS ELAPSED_S
FROM TABLE(FINCORE_ADMIN.INFORMATION_SCHEMA.QUERY_HISTORY_BY_SESSION(RESULT_LIMIT => 500))
WHERE QUERY_TAG LIKE 'F05_VAR_%' ORDER BY START_TIME;

-- ===== YOUR TURN 2 =====
-- GET_QUERY_OPERATOR_STATS takes one constant query id, so put each id in a session variable first.
SET COLD_QID = (SELECT MAX(QUERY_ID) FROM FINCORE_ADMIN.OPS.F05_EVIDENCE WHERE TEST = 'WH_COLD');
SET WARM_QID = (SELECT MAX(QUERY_ID) FROM FINCORE_ADMIN.OPS.F05_EVIDENCE WHERE TEST = 'WH_WARM');

SELECT 'COLD' AS RUN, OPERATOR_STATISTICS:io:percentage_scanned_from_cache::FLOAT AS PCT_FROM_CACHE
FROM TABLE(GET_QUERY_OPERATOR_STATS($COLD_QID)) WHERE OPERATOR_TYPE = 'TableScan'
UNION ALL
SELECT 'WARM', OPERATOR_STATISTICS:io:percentage_scanned_from_cache::FLOAT
FROM TABLE(GET_QUERY_OPERATOR_STATS($WARM_QID)) WHERE OPERATOR_TYPE = 'TableScan';

SELECT QUERY_TAG, ROUND(TOTAL_ELAPSED_TIME / 1000, 2) AS ELAPSED_S
FROM TABLE(FINCORE_ADMIN.INFORMATION_SCHEMA.QUERY_HISTORY_BY_SESSION(RESULT_LIMIT => 200))
WHERE QUERY_TAG IN ('F05_WH_COLD', 'F05_WH_WARM') AND QUERY_TYPE = 'SELECT';
-- Expect cold ≈ 0%, warm high (often close to 100%).

-- ===== Break/fix =====
-- Why: CURRENT_TIMESTAMP() is evaluated at run time, so every refresh is a new query to the result cache.
-- Fix: compare dates against CURRENT_DATE() (allowed for reuse). It still means "last 30 days"; the window now
-- moves once a day instead of every second, which is what a daily-grain executive tile should do anyway.
USE WAREHOUSE FC_BI_WH;
ALTER SESSION SET USE_CACHED_RESULT = TRUE;
ALTER SESSION SET QUERY_TAG = 'F05_BF_FIX_1';
SELECT CHANNEL, COUNT(*) AS TXNS, SUM(AMOUNT) AS TOTAL
FROM FINCORE_RAW.CORE_BANKING.TRANSACTIONS
WHERE TXN_DATE >= DATEADD(day, -30, CURRENT_DATE())
GROUP BY CHANNEL ORDER BY TOTAL DESC;
ALTER SESSION SET QUERY_TAG = 'F05_BF_FIX_2';
SELECT CHANNEL, COUNT(*) AS TXNS, SUM(AMOUNT) AS TOTAL
FROM FINCORE_RAW.CORE_BANKING.TRANSACTIONS
WHERE TXN_DATE >= DATEADD(day, -30, CURRENT_DATE())
GROUP BY CHANNEL ORDER BY TOTAL DESC;
ALTER SESSION UNSET QUERY_TAG;
-- Other valid fixes: the BI tool sends the start date as a literal parameter, or the tile reads a small
-- pre-aggregated table refreshed when data lands (Dynamic Table in P02). Bonus: filtering on TXN_DATE
-- instead of TXN_TS is also the better-pruning form (F03).

/* ===== Skip Test answers =====
Q1. Metadata: cloud services layer, permanent, kept current with the data, no warehouse needed (COUNT/MIN/MAX etc.).
    Result cache: cloud services layer, 24 h (reset on each reuse, max 31 days), cleared by data changes; no warehouse.
    Warehouse cache: the warehouse's local SSD, lasts while the warehouse runs, cleared on suspend/resize; needs the warehouse.
Q2. CURRENT_TIMESTAMP: no. CURRENT_DATE: yes. Different role: yes if the role has the needed privileges
    (and the other conditions hold). Row inserted: no.
Q3. Each morning the first queries hit a cold warehouse cache (it suspended overnight) and often a stale result
    cache (overnight loads changed the data). Options: raise AUTO_SUSPEND for the BI warehouse during business
    hours, or warm it after the nightly load with a scheduled task that runs the main dashboard queries.
    Both cost credits: weigh them against user experience.
*/
