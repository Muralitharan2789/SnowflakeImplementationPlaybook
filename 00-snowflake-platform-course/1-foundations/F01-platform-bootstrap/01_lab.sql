/* =====================================================================================================
   F01 · 01_lab.sql : Platform bootstrap
   -----------------------------------------------------------------------------------------------------
   Run section by section in a Snowsight worksheet. Fill every "-- YOUR TURN" before moving on.
   Answers: solutions/solutions.sql (try first!).
   Order: sections 1-3 here -> run 01b_seed_source.sql -> section 4 here.
   ===================================================================================================== */


/* =====================================================================================================
   SECTION 1: Warehouses, one per workload
   -----------------------------------------------------------------------------------------------------
   NOTE: A warehouse is compute only. It holds no data, so you can have many of them on the same tables.
   Splitting by workload (load / transform / BI / admin) means a heavy load never slows a dashboard,
   and each one shows up separately on the bill. Billing is per second, with a 60-second minimum
   every time a warehouse resumes.
   ===================================================================================================== */
USE ROLE SYSADMIN;

CREATE WAREHOUSE IF NOT EXISTS FC_LOAD_WH
  WAREHOUSE_SIZE = 'XSMALL'
  AUTO_SUSPEND = 60
  AUTO_RESUME = TRUE
  INITIALLY_SUSPENDED = TRUE          -- without this, CREATE starts the warehouse and billing
  COMMENT = 'FinCore: ingestion (COPY, Snowpipe fallbacks)';

CREATE WAREHOUSE IF NOT EXISTS FC_TRANSFORM_WH
  WAREHOUSE_SIZE = 'XSMALL' AUTO_SUSPEND = 60 AUTO_RESUME = TRUE INITIALLY_SUSPENDED = TRUE
  COMMENT = 'FinCore: transformations (dbt, tasks, dynamic tables)';

CREATE WAREHOUSE IF NOT EXISTS FC_ADMIN_WH
  WAREHOUSE_SIZE = 'XSMALL' AUTO_SUSPEND = 60 AUTO_RESUME = TRUE INITIALLY_SUSPENDED = TRUE
  COMMENT = 'FinCore: platform admin and monitoring queries';

-- YOUR TURN 1: create FC_BI_WH for dashboards.
--   XS, auto-suspend 60, auto-resume, initially suspended,
--   multi-cluster: MIN_CLUSTER_COUNT 1, MAX_CLUSTER_COUNT 3, SCALING_POLICY STANDARD,
--   comment 'FinCore: BI and analyst queries'.
--   (Multi-cluster needs Enterprise edition. You'll load-test it in F02.)

CREATE WAREHOUSE IF NOT EXISTS FC_BI_WH
  WAREHOUSE_SIZE = 'XSMALL' AUTO_SUSPEND = 60 AUTO_RESUME = TRUE INITIALLY_SUSPENDED = TRUE
  MIN_CLUSTER_COUNT = 1 MAX_CLUSTER_COUNT = 3 SCALING_POLICY = 'STANDARD'
  COMMENT = 'FinCore: BI and analyst queries';


SHOW WAREHOUSES LIKE 'FC_%';


/* =====================================================================================================
   SECTION 2: Databases and schemas, one database per layer
   -----------------------------------------------------------------------------------------------------
   NOTE: Database-per-layer makes access control simple (grant a role a whole layer) and lets you set
   different Time Travel retention per layer. You'll challenge this choice in A01.
   ===================================================================================================== */
-- OWNERSHIP PRE-CHECK: IF NOT EXISTS silently skips objects that already exist. If an earlier attempt ran
-- as ACCOUNTADMIN, SYSADMIN will not own them and later CREATE TABLE fails with "Insufficient privileges".
-- Check the "owner" column: every FINCORE_* database must be SYSADMIN.
SHOW DATABASES LIKE 'FINCORE%';
-- If any says ACCOUNTADMIN, repair it once (repeat per database, and per schema inside it), then continue:
--   USE ROLE ACCOUNTADMIN;
--   GRANT OWNERSHIP ON DATABASE FINCORE_SRC TO ROLE SYSADMIN COPY CURRENT GRANTS;
--   GRANT OWNERSHIP ON ALL SCHEMAS IN DATABASE FINCORE_SRC TO ROLE SYSADMIN COPY CURRENT GRANTS;
--   GRANT OWNERSHIP ON ALL TABLES  IN DATABASE FINCORE_SRC TO ROLE SYSADMIN COPY CURRENT GRANTS;
--   USE ROLE SYSADMIN;

CREATE DATABASE IF NOT EXISTS FINCORE_SRC       COMMENT = 'Simulated FinCore source systems (lab only)';
CREATE DATABASE IF NOT EXISTS FINCORE_RAW       COMMENT = 'Landing + raw: data as received';
CREATE DATABASE IF NOT EXISTS FINCORE_CORE      COMMENT = 'Cleaned, conformed, modelled';
CREATE DATABASE IF NOT EXISTS FINCORE_ANALYTICS COMMENT = 'Consumption: BI, data products';
CREATE DATABASE IF NOT EXISTS FINCORE_ADMIN     COMMENT = 'Platform control tables, monitoring, baselines';

CREATE SCHEMA IF NOT EXISTS FINCORE_SRC.CORE_BANKING;
CREATE SCHEMA IF NOT EXISTS FINCORE_RAW.LANDING      COMMENT = 'Stages and file formats';
CREATE SCHEMA IF NOT EXISTS FINCORE_RAW.CORE_BANKING;
CREATE SCHEMA IF NOT EXISTS FINCORE_RAW.CRM;
CREATE SCHEMA IF NOT EXISTS FINCORE_RAW.CARDS;

-- YOUR TURN 2: create the remaining schemas from the acceptance criteria table in 00_PLAN.md
--   (FINCORE_CORE: BANKING, CARDS; FINCORE_ANALYTICS: REPORTING; FINCORE_ADMIN: OPS).
CREATE SCHEMA IF NOT EXISTS FINCORE_CORE.BANKING;
CREATE SCHEMA IF NOT EXISTS FINCORE_CORE.CARDS;
CREATE SCHEMA IF NOT EXISTS FINCORE_ANALYTICS.REPORTING;
CREATE SCHEMA IF NOT EXISTS FINCORE_ADMIN.OPS;



-- Every new database gets a PUBLIC schema. We don't use it. Drop it so nobody builds there by accident.
DROP SCHEMA IF EXISTS FINCORE_RAW.PUBLIC;
DROP SCHEMA IF EXISTS FINCORE_CORE.PUBLIC;
DROP SCHEMA IF EXISTS FINCORE_ANALYTICS.PUBLIC;
DROP SCHEMA IF EXISTS FINCORE_ADMIN.PUBLIC;
DROP SCHEMA IF EXISTS FINCORE_SRC.PUBLIC;


/* =====================================================================================================
   SECTION 3: Cost guardrail
   -----------------------------------------------------------------------------------------------------
   NOTE: A resource monitor counts the credits of the warehouses attached to it. It can notify, suspend
   (lets running queries finish) or suspend immediately (cancels them). It does NOT cover serverless
   features (Snowpipe, automatic clustering, serverless tasks): you'll use budgets for those in P06.
   Only ACCOUNTADMIN can create monitors and attach them.
   ===================================================================================================== */
USE ROLE ACCOUNTADMIN;

CREATE RESOURCE MONITOR IF NOT EXISTS FC_MONTHLY_RM
  WITH CREDIT_QUOTA = 50
       FREQUENCY = MONTHLY
       START_TIMESTAMP = IMMEDIATELY
  TRIGGERS ON 75  PERCENT DO NOTIFY
           ON 100 PERCENT DO SUSPEND
           ON 110 PERCENT DO SUSPEND_IMMEDIATE;

ALTER WAREHOUSE FC_LOAD_WH      SET RESOURCE_MONITOR = FC_MONTHLY_RM;
ALTER WAREHOUSE FC_TRANSFORM_WH SET RESOURCE_MONITOR = FC_MONTHLY_RM;
-- YOUR TURN 3: attach the monitor to the other two warehouses.
ALTER WAREHOUSE FC_BI_WH    SET RESOURCE_MONITOR = FC_MONTHLY_RM;
ALTER WAREHOUSE FC_ADMIN_WH SET RESOURCE_MONITOR = FC_MONTHLY_RM;



USE ROLE SYSADMIN;

/* ---> Now run 01b_seed_source.sql (3-8 minutes), then come back for section 4. <--- */


/* =====================================================================================================
   SECTION 4: Explore the account: three ways to ask "what's here?"
   -----------------------------------------------------------------------------------------------------
   SHOW ...                  instant, metadata only, works without a running warehouse
   <db>.INFORMATION_SCHEMA   real-time, one database, short history, no dropped objects
   SNOWFLAKE.ACCOUNT_USAGE   whole account, 365 days, includes dropped objects, 45 min-3 h delayed
   ===================================================================================================== */
USE WAREHOUSE FC_ADMIN_WH;

-- 4a. SHOW + RESULT_SCAN: turn SHOW output into a table you can filter.
--     Column names from SHOW are lower-case and must be double-quoted.
SHOW WAREHOUSES LIKE 'FC_%';
SELECT "name", "size", "auto_suspend", "min_cluster_count", "max_cluster_count", "resource_monitor"
FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()));

-- 4b. INFORMATION_SCHEMA: table sizes in the source database
SELECT TABLE_NAME, ROW_COUNT, ROUND(BYTES / POWER(1024, 3), 2) AS GB
FROM FINCORE_SRC.INFORMATION_SCHEMA.TABLES
WHERE TABLE_SCHEMA = 'CORE_BANKING'
ORDER BY BYTES DESC;

-- 4c. ACCOUNT_USAGE needs ACCOUNTADMIN (or a role granted SNOWFLAKE database roles; you'll set that up in F08).
USE ROLE ACCOUNTADMIN;

-- Credits per warehouse, last 7 days (the FC_ warehouses may not show yet: there's a delay)
SELECT * FROM SNOWFLAKE.ACCOUNT_USAGE.WAREHOUSE_METERING_HISTORY LIMIT 100;

SELECT WAREHOUSE_NAME, ROUND(SUM(CREDITS_USED), 3) AS CREDITS
FROM SNOWFLAKE.ACCOUNT_USAGE.WAREHOUSE_METERING_HISTORY
WHERE START_TIME >= DATEADD(day, -7, CURRENT_TIMESTAMP())
GROUP BY 1 ORDER BY 2 DESC;



-- YOUR TURN 4: list every table dropped in the account in the last 7 days
--   (database, schema, table, when dropped). Hint: ACCOUNT_USAGE.TABLES has a DELETED column.
SELECT TABLE_CATALOG, TABLE_SCHEMA, TABLE_NAME, DELETED
FROM SNOWFLAKE.ACCOUNT_USAGE.TABLES
WHERE DELETED >= DATEADD(day, -7, CURRENT_TIMESTAMP())
ORDER BY DELETED DESC;


-- YOUR TURN 5: how long ago did each FC_ warehouse last run a query?
--   Use INFORMATION_SCHEMA.QUERY_HISTORY() (a table function, real-time, last 7 days).
--   Expect FC_SEED_WH to appear even though it's been dropped. Why can you still see it?
SELECT WAREHOUSE_NAME,
       MAX(END_TIME)                                                   AS LAST_QUERY_AT,
       DATEDIFF(minute, MAX(END_TIME), CURRENT_TIMESTAMP())            AS MINUTES_AGO
FROM TABLE(FINCORE_ADMIN.INFORMATION_SCHEMA.QUERY_HISTORY(
         END_TIME_RANGE_START => DATEADD('day', -6, CURRENT_TIMESTAMP()),   -- keeps it fast; 7 days is the limit
         RESULT_LIMIT         => 10000))
WHERE WAREHOUSE_NAME LIKE 'FC_%'
GROUP BY 1 ORDER BY 2 DESC;


USE ROLE SYSADMIN;
-- Done. Next: 02_break_fix.sql
