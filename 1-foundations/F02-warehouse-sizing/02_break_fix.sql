/* =====================================================================================================
   F02 · 02_break_fix.sql : "The nightly job is slow. The vendor says buy a LARGE warehouse."
   -----------------------------------------------------------------------------------------------------
   The nightly job builds "latest transaction per account" for the fraud team.

   CHALLENGE (30 min):
     1. Run the job as-is on FC_TEST_XS (tag F02_BF_WINDOW). It takes a few minutes, so let it run.
     2. Use query history (and the Query Profile in Snowsight) to find out WHY it's slow.
        Look at: elapsed time, spilling, which operator takes the most time.
     3. Rewrite it so it produces the same answer (one row per account: its latest TXN_ID, TXN_TS, AMOUNT)
        on the SAME XS warehouse, faster and without spilling. Tag your version F02_BF_FIXED.
     4. Prove the two outputs match (row counts, and zero rows from an EXCEPT in both directions).
   Hint if stuck after 15 min: the job sorts 100M rows just to keep one per group. Is there an
   aggregate function that returns "the value of X at the max of Y"?
   ===================================================================================================== */
USE ROLE SYSADMIN;
USE WAREHOUSE FC_TEST_XS;
ALTER SESSION SET USE_CACHED_RESULT = FALSE;

-- ------------------------------ the job as written today ------------------------------
ALTER SESSION SET QUERY_TAG = 'F02_BF_WINDOW';
CREATE OR REPLACE TRANSIENT TABLE FINCORE_ADMIN.OPS.F02_LATEST_TXN_V1 AS
SELECT ACCOUNT_ID, TXN_ID, TXN_TS, AMOUNT
FROM FINCORE_SRC.CORE_BANKING.TRANSACTIONS
QUALIFY ROW_NUMBER() OVER (PARTITION BY ACCOUNT_ID ORDER BY TXN_TS DESC, TXN_ID DESC) = 1;
-- --------------------------------------------------------------------------------------

-- Diagnose here



-- Your rewrite here (write into FINCORE_ADMIN.OPS.F02_LATEST_TXN_V2, tag F02_BF_FIXED)
ALTER SESSION SET QUERY_TAG = 'F02_BF_FIXED';



-- Prove they match here
ALTER SESSION UNSET QUERY_TAG;



ALTER SESSION UNSET USE_CACHED_RESULT;
