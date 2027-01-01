/* =====================================================================================================
   F05 · 02_break_fix.sql : "The executive tile never gets faster"
   -----------------------------------------------------------------------------------------------------
   The CEO dashboard refreshes this tile every 5 minutes for 40 executives. Every refresh really runs,
   even though the data only changes a few times a day.

   CHALLENGE (20 min):
     1. Run the tile query 3 times (tags F05_BF_1..3) and show that none of them reused a result.
     2. Find out why.
     3. Rewrite it so repeat runs come from the result cache, while it still means "the last 30 days".
        Run your version twice with tags F05_BF_FIX_1 and F05_BF_FIX_2. F05_BF_FIX_2 must scan 0 bytes.
   ===================================================================================================== */
USE ROLE SYSADMIN;
USE WAREHOUSE FC_BI_WH;
ALTER SESSION SET USE_CACHED_RESULT = TRUE;

-- ------------------------------ the tile query as the BI tool sends it ------------------------------
ALTER SESSION SET QUERY_TAG = 'F05_BF_1';
SELECT CHANNEL, COUNT(*) AS TXNS, SUM(AMOUNT) AS TOTAL
FROM FINCORE_RAW.CORE_BANKING.TRANSACTIONS
WHERE TXN_TS >= DATEADD(day, -30, CURRENT_TIMESTAMP())
GROUP BY CHANNEL ORDER BY TOTAL DESC;
-- -------------------------------------------------------------------------------------------------------
-- Run it again with QUERY_TAG F05_BF_2 and F05_BF_3, then check BYTES_SCANNED in QUERY_HISTORY_BY_SESSION.



-- Your fixed version (tags F05_BF_FIX_1, then F05_BF_FIX_2)



ALTER SESSION UNSET QUERY_TAG;
