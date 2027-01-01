/* =====================================================================================================
   P05e · 02_break_fix.sql : "Query Acceleration doubled the bill"
   -----------------------------------------------------------------------------------------------------
   THE SITUATION
     After your demo, someone enabled Query Acceleration on FC_PERF_WH "with no limit, so it's always fast".
     Finance now sees a serverless line item that is bigger than the warehouse itself.

   YOUR JOB
     1. Find the setting and explain what it means.
     2. Pick a ceiling from evidence (the estimate), not from a guess.
     3. Prove the big scan is still at least 2x faster than without acceleration, with the result unchanged.
   ===================================================================================================== */
USE ROLE FR_DATA_ENGINEER;
USE WAREHOUSE FC_PERF_WH;

-- ---------------------------------------------------------------------------------------------------
-- SETUP
-- ---------------------------------------------------------------------------------------------------
ALTER WAREHOUSE FC_PERF_WH SET ENABLE_QUERY_ACCELERATION = TRUE QUERY_ACCELERATION_MAX_SCALE_FACTOR = 0;
-- ---------------------------------------------------------------------------------------------------

-- YOUR TURN 1: show the warehouse's QAS settings. What does a scale factor of 0 mean?



-- YOUR TURN 2: from SYSTEM$ESTIMATE_QUERY_ACCELERATION on the P05E_QAS_OFF query, pick the smallest factor
--   that gets most of the gain (where the estimated time stops dropping much). Set it.



-- YOUR TURN 3: measure the big scan again as P05E_BF_QAS_CAPPED and compare with P05E_QAS_OFF.



-- YOUR TURN 4 (worksheet): write the platform rule: who may enable QAS, on which warehouses, with what ceiling,
--   and which view finance watches.

-- Leave QAS off for the rest of the week (cost)
ALTER WAREHOUSE FC_PERF_WH SET ENABLE_QUERY_ACCELERATION = FALSE;
-- Then run 03_prove.sql (it checks the ceiling you chose was recorded, so don't unset the factor)
