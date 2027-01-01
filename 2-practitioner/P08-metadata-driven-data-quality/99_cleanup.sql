-- Lesson 01 cleanup: removes everything 01_setup_and_run.sql created.
-- SAFETY: everything lives in DMF_DB. Run the check below first. If DMF_DB existed in your
-- account BEFORE this lesson, do NOT run section 3; use section 2 only.

-- 1. Check what is in DMF_DB before deleting anything ----------------------
SHOW OBJECTS IN DATABASE DMF_DB;
SHOW USER FUNCTIONS IN DATABASE DMF_DB;
SHOW PROCEDURES IN DATABASE DMF_DB;

-- 2. Object-level cleanup (safe even if DMF_DB is shared) -------------------
USE SCHEMA DMF_DB.PUBLIC;

-- Detach DMFs (dropping the tables would do this too; explicit is clearer)
ALTER TABLE IF EXISTS CUSTOMER DROP DATA METRIC FUNCTION SNOWFLAKE.CORE.NULL_COUNT ON (C_PHONE);
ALTER TABLE IF EXISTS CUSTOMER DROP DATA METRIC FUNCTION CHECK_HIGH_ACCTBAL ON (C_ACCTBAL);
ALTER TABLE IF EXISTS CUSTOMER DROP DATA METRIC FUNCTION SNOWFLAKE.CORE.ACCEPTED_VALUES ON (C_MKTSEGMENT);
ALTER TABLE IF EXISTS CUSTOMER DROP DATA METRIC FUNCTION SNOWFLAKE.CORE.DUPLICATE_COUNT ON (C_NAME); -- stretch exercise
ALTER TABLE IF EXISTS ORDERS   DROP DATA METRIC FUNCTION CHECK_NEGATIVE_TOTALPRICE ON (O_TOTALPRICE);
-- Errors on lines above just mean that DMF was never attached; ignore and continue.

ALTER TABLE IF EXISTS CUSTOMER UNSET DATA_METRIC_SCHEDULE;
ALTER TABLE IF EXISTS ORDERS   UNSET DATA_METRIC_SCHEDULE;

DROP PROCEDURE IF EXISTS RUN_DMFS_MANUALLY();
DROP PROCEDURE IF EXISTS APPLY_PENDING_DMFS();
-- If you also ran lesson 02, its wrapper SP_EXECUTE_DQ_RUN lives here too. Its own cleanup drops it;
-- this line covers the case where you skipped that script (section 3 would remove it anyway).
DROP PROCEDURE IF EXISTS SP_EXECUTE_DQ_RUN();

DROP VIEW IF EXISTS VW_DQ_LATEST;   -- must go before the tables it reads from

DROP TABLE IF EXISTS DATA_QUALITY_ALERTS;
DROP TABLE IF EXISTS DATA_QUALITY_AUDIT_LOG;
DROP TABLE IF EXISTS DMF_METADATA;

DROP FUNCTION IF EXISTS CHECK_HIGH_ACCTBAL(TABLE(NUMBER));
DROP FUNCTION IF EXISTS CHECK_NEGATIVE_TOTALPRICE(TABLE(NUMBER));

DROP TABLE IF EXISTS ORDERS;
DROP TABLE IF EXISTS CUSTOMER;

-- 3. Full cleanup: drop the whole sandbox database (only if you created DMF_DB for this lesson)
DROP DATABASE IF EXISTS DMF_DB;

-- 4. Verify ------------------------------------------------------------------
SHOW DATABASES LIKE 'DMF_DB';   -- expect zero rows
-- Note: DMF measurement history is stored by Snowflake in a system-managed event table and is
-- removed automatically with the tables; there is nothing else to clean up. Dropped objects can be
-- restored for the Time Travel period (UNDROP DATABASE DMF_DB) if you change your mind.
