/* =====================================================================================================
   P05c · 02_break_fix.sql : two bad clustering keys
   -----------------------------------------------------------------------------------------------------
   THE SITUATION
     Two engineers "helped" while you were out:
       - Fraud complained about slow account lookups, so someone clustered TXN_BF_ACCT on ACCOUNT_ID.
         Since then the date dashboards on that table are slow.
       - Someone else read that "a clustering key makes things faster" and put one on TXN_BF_CHANNEL.
     (Automatic clustering is suspended on both so the break doesn't cost you credits. On a real account
      it would be running, and billing, all the time.)

   YOUR JOB
     1. Find which tables have clustering keys, and on what.
     2. Prove the damage with numbers.
     3. Fix both, and say what fraud should get instead for account lookups.
   ===================================================================================================== */
USE ROLE FR_DATA_ENGINEER;
USE WAREHOUSE FC_PERF_WH;
USE SCHEMA FINCORE_RAW.PERF_LAB;

-- ---------------------------------------------------------------------------------------------------
-- SETUP (run it; it simulates the finished result of the bad keys)
-- ---------------------------------------------------------------------------------------------------
ALTER WAREHOUSE FC_PERF_WH SET WAREHOUSE_SIZE = 'MEDIUM';
CREATE OR REPLACE TABLE FINCORE_RAW.PERF_LAB.TXN_BF_ACCT AS SELECT * FROM FINCORE_RAW.PERF_LAB.TXN_2024_SORTED ORDER BY ACCOUNT_ID;
ALTER WAREHOUSE FC_PERF_WH SET WAREHOUSE_SIZE = 'XSMALL';
ALTER TABLE FINCORE_RAW.PERF_LAB.TXN_BF_ACCT CLUSTER BY (ACCOUNT_ID);
ALTER TABLE FINCORE_RAW.PERF_LAB.TXN_BF_ACCT SUSPEND RECLUSTER;

CREATE OR REPLACE TABLE FINCORE_RAW.PERF_LAB.TXN_BF_CHANNEL CLONE FINCORE_RAW.PERF_LAB.TXN_2024_SORTED;
ALTER TABLE FINCORE_RAW.PERF_LAB.TXN_BF_CHANNEL CLUSTER BY (CHANNEL);
ALTER TABLE FINCORE_RAW.PERF_LAB.TXN_BF_CHANNEL SUSPEND RECLUSTER;
-- ---------------------------------------------------------------------------------------------------

-- YOUR TURN 1: list every table in PERF_LAB with a clustering key, the key, and whether automatic clustering is on.



-- YOUR TURN 2: prove the damage.
--   a) date query (QD) on TXN_BF_ACCT: label P05C_BF_ACCT_QD
--   b) clustering information of TXN_BF_CHANNEL for its own key: how many distinct values, how much could it ever prune?
--   c) in one line each: what would each key cost per month if automatic clustering were resumed?



-- YOUR TURN 3: fix both.
--   TXN_BF_ACCT:    back to date order. Use the existing approach (no serverless cost), and remove the key.
--   TXN_BF_CHANNEL: remove the key. (Is a re-sort needed? Check its date pruning first.)
--   Then measure QD on TXN_BF_ACCT again as P05C_BF_ACCT_QD_FIXED.



-- YOUR TURN 4 (worksheet): what do you give fraud for fast account lookups, without hurting dates? (Preview of P05d.)

-- Then run 03_prove.sql
