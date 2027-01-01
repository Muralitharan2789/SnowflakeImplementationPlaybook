/* =====================================================================================================
   F01 · 02_break_fix.sql : "Someone created warehouses outside the standard"
   -----------------------------------------------------------------------------------------------------
   Run the setup block below WITHOUT reading it closely. Then do the challenge.

   CHALLENGE (20 min):
     1. Write ONE query over SHOW WAREHOUSES output that lists every FC_ warehouse breaking the standard:
          - auto-suspend missing or over 60 seconds
          - auto-resume off
          - no resource monitor
          - no comment
        and says WHICH rule each one breaks.
     2. Fix every violation with ALTER WAREHOUSE (don't drop and recreate: in real life other teams' jobs
        point at these names).
     3. Re-run your query: it must return zero rows.
   This query becomes your platform's daily "warehouse standards check" (you'll schedule it in A06).
   ===================================================================================================== */

-- ------------------------------ setup: don't read, just run ------------------------------
USE ROLE SYSADMIN;
CREATE OR REPLACE WAREHOUSE FC_ADHOC_WH   WAREHOUSE_SIZE='SMALL'  AUTO_SUSPEND=0    AUTO_RESUME=TRUE  INITIALLY_SUSPENDED=TRUE;
CREATE OR REPLACE WAREHOUSE FC_REPORTS_WH WAREHOUSE_SIZE='XSMALL' AUTO_SUSPEND=1800 AUTO_RESUME=FALSE INITIALLY_SUSPENDED=TRUE COMMENT='Finance month-end reports';
ALTER WAREHOUSE FC_TRANSFORM_WH UNSET COMMENT;
-- ------------------------------------------------------------------------------------------

-- Your query here (hint: SHOW WAREHOUSES LIKE 'FC_%'; then SELECT ... FROM TABLE(RESULT_SCAN(LAST_QUERY_ID())) ).
-- Watch out: in SHOW output, "auto_suspend" is NULL or 0 when it never suspends, and "resource_monitor"
-- is the STRING 'null' when none is set.
USE ROLE ACCOUNTADMIN;
SELECT WAREHOUSE_NAME, ROUND(SUM(CREDITS_USED), 3) AS CREDITS
FROM SNOWFLAKE.ACCOUNT_USAGE.WAREHOUSE_METERING_HISTORY
WHERE START_TIME >= DATEADD(day, -1, CURRENT_DATE())
  AND START_TIME <  CURRENT_DATE()
GROUP BY 1 ORDER BY 2 DESC LIMIT 5;



-- Your fixes here. (Attaching a resource monitor needs ACCOUNTADMIN.)
SHOW WAREHOUSES LIKE 'FC_%';
-- Pattern: build an array of broken rules per warehouse (NULLs dropped), then FLATTEN to one row per rule.
SELECT w."name" AS WAREHOUSE, f.VALUE::STRING AS RULE_BROKEN
FROM TABLE(RESULT_SCAN(LAST_QUERY_ID())) w,
LATERAL FLATTEN(INPUT => ARRAY_CONSTRUCT_COMPACT(
    IFF(COALESCE(w."auto_suspend", 0) = 0 OR w."auto_suspend" > 60, 'auto-suspend missing or > 60 s', NULL),
    IFF(w."auto_resume" = 'false',            'auto-resume off',     NULL),
    IFF(w."resource_monitor" = 'null',        'no resource monitor', NULL),
    IFF(COALESCE(w."comment", '') = '',       'no comment',          NULL)
)) f
ORDER BY 1, 2;


USE ROLE SYSADMIN;
ALTER WAREHOUSE FC_ADHOC_WH     SET AUTO_SUSPEND = 60 COMMENT = 'Ad hoc (to be removed)';
ALTER WAREHOUSE FC_REPORTS_WH   SET AUTO_SUSPEND = 60 AUTO_RESUME = TRUE;
ALTER WAREHOUSE FC_TRANSFORM_WH SET COMMENT = 'FinCore: transformations (dbt, tasks, dynamic tables)';
USE ROLE ACCOUNTADMIN;
ALTER WAREHOUSE FC_ADHOC_WH   SET RESOURCE_MONITOR = FC_MONTHLY_RM;
ALTER WAREHOUSE FC_REPORTS_WH SET RESOURCE_MONITOR = FC_MONTHLY_RM;
USE ROLE SYSADMIN;
DROP WAREHOUSE IF EXISTS FC_ADHOC_WH;
DROP WAREHOUSE IF EXISTS FC_REPORTS_WH;




-- When FC_ADHOC_WH and FC_REPORTS_WH pass, drop them: they're not part of the FinCore design.
-- DROP WAREHOUSE IF EXISTS FC_ADHOC_WH;
-- DROP WAREHOUSE IF EXISTS FC_REPORTS_WH;
