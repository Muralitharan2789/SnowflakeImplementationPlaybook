/* =====================================================================================================
   PERFORMANCE WEEK · 99_cleanup_week.sql
   Run at the end of the week, after P05f and after you've copied your numbers into the worksheets.
   Removes the sandbox, the extra warehouses and the serverless features that keep costing credits
   (automatic clustering, Search Optimization, materialized views, dynamic tables live in PERF_LAB).
   Keeps: FINCORE_ADMIN.OPS.PERF_EVIDENCE (your evidence) and the DIAGNOSE / MEASURE_QUERY / PERF_COMPARE
   procedures, which later lessons (A06, capstone) reuse.
   ===================================================================================================== */
USE ROLE FR_DATA_ENGINEER;
DROP SCHEMA IF EXISTS FINCORE_RAW.PERF_LAB;          -- drops every table, MV, DT, UDF and the SOS/clustering on them

USE ROLE SYSADMIN;
DROP WAREHOUSE IF EXISTS FC_INTERACTIVE_WH;          -- P05e optional section (it may not auto-suspend: don't leave it)
DROP WAREHOUSE IF EXISTS FC_PERF_WH;

USE ROLE USERADMIN;
DROP ROLE IF EXISTS AR_WH_PERF;

-- Optional: take ACCOUNT_USAGE access back from engineers if your standard says only FR_AUDITOR has it
-- USE ROLE ACCOUNTADMIN;
-- REVOKE DATABASE ROLE SNOWFLAKE.GOVERNANCE_VIEWER FROM ROLE FR_DATA_ENGINEER;
-- REVOKE DATABASE ROLE SNOWFLAKE.USAGE_VIEWER      FROM ROLE FR_DATA_ENGINEER;
