/* F01 solutions: try first, then compare. */

-- Same role as the lab: objects created here must be owned by SYSADMIN, never ACCOUNTADMIN.
USE ROLE SYSADMIN;
USE WAREHOUSE FC_ADMIN_WH;

-- ===== YOUR TURN 1 =====
CREATE WAREHOUSE IF NOT EXISTS FC_BI_WH
  WAREHOUSE_SIZE = 'XSMALL' AUTO_SUSPEND = 60 AUTO_RESUME = TRUE INITIALLY_SUSPENDED = TRUE
  MIN_CLUSTER_COUNT = 1 MAX_CLUSTER_COUNT = 3 SCALING_POLICY = 'STANDARD'
  COMMENT = 'FinCore: BI and analyst queries';

-- ===== YOUR TURN 2 =====
CREATE SCHEMA IF NOT EXISTS FINCORE_CORE.BANKING;
CREATE SCHEMA IF NOT EXISTS FINCORE_CORE.CARDS;
CREATE SCHEMA IF NOT EXISTS FINCORE_ANALYTICS.REPORTING;
CREATE SCHEMA IF NOT EXISTS FINCORE_ADMIN.OPS;

-- ===== YOUR TURN 3 =====
USE ROLE ACCOUNTADMIN;
ALTER WAREHOUSE FC_BI_WH    SET RESOURCE_MONITOR = FC_MONTHLY_RM;
ALTER WAREHOUSE FC_ADMIN_WH SET RESOURCE_MONITOR = FC_MONTHLY_RM;

-- ===== YOUR TURN 4 (also Skip Test Q3) =====
-- ACCOUNT_USAGE, because INFORMATION_SCHEMA only shows objects that exist now, one database at a time.
SELECT TABLE_CATALOG, TABLE_SCHEMA, TABLE_NAME, DELETED
FROM SNOWFLAKE.ACCOUNT_USAGE.TABLES
WHERE DELETED >= DATEADD(day, -7, CURRENT_TIMESTAMP())
ORDER BY DELETED DESC;

-- ===== YOUR TURN 5 =====
-- The QUERY_HISTORY table function reports queries; it doesn't care whether the warehouse still exists.
SELECT WAREHOUSE_NAME,
       MAX(END_TIME)                                                   AS LAST_QUERY_AT,
       DATEDIFF(minute, MAX(END_TIME), CURRENT_TIMESTAMP())            AS MINUTES_AGO
FROM TABLE(FINCORE_ADMIN.INFORMATION_SCHEMA.QUERY_HISTORY(RESULT_LIMIT => 10000))
WHERE WAREHOUSE_NAME LIKE 'FC_%'
GROUP BY 1 ORDER BY 2 DESC;

-- ===== Skip Test Q2: top 5 warehouses by credits yesterday =====
USE ROLE ACCOUNTADMIN;
SELECT WAREHOUSE_NAME, ROUND(SUM(CREDITS_USED), 3) AS CREDITS
FROM SNOWFLAKE.ACCOUNT_USAGE.WAREHOUSE_METERING_HISTORY
WHERE START_TIME >= DATEADD(day, -1, CURRENT_DATE())
  AND START_TIME <  CURRENT_DATE()
GROUP BY 1 ORDER BY 2 DESC LIMIT 5;

-- ===== Skip Test Q4 =====
-- Auto-suspend over 5 minutes (or never suspends), or no resource monitor
SHOW WAREHOUSES;
SELECT "name", "auto_suspend", "resource_monitor"
FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()))
WHERE COALESCE("auto_suspend", 0) = 0 OR "auto_suspend" > 300 OR "resource_monitor" = 'null';

-- ===== Break/fix query (the daily warehouse standards check) =====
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

-- ===== Break/fix fixes =====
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
