-- Lesson 02 cleanup: removes everything 01_setup.sql created. Does NOT touch lesson 01's objects.
-- Run lesson 02 cleanup BEFORE lesson 01's cleanup (01's drops DMF_DB, which would drop these anyway).

USE ROLE ACCOUNTADMIN;
USE SCHEMA DMF_DB.PUBLIC;

-- 0. FIRST, in claude.ai: Settings -> Connectors -> remove the Snowflake connector (revokes Claude's side).

-- 1. Cut off access immediately: the integration issues the tokens, so drop it first.
DROP SECURITY INTEGRATION IF EXISTS MCP_DEMO_OAUTH_INT;

-- 2. Remove the AI-facing objects, outermost first
DROP MCP SERVER      IF EXISTS DMF_DB.PUBLIC.DQ_MCP_SERVER;
DROP AGENT           IF EXISTS DMF_DB.PUBLIC.DQ_OPERATIONS_AGENT;
DROP SEMANTIC VIEW   IF EXISTS DMF_DB.PUBLIC.SV_DATA_QUALITY;
DROP PROCEDURE       IF EXISTS DMF_DB.PUBLIC.SP_EXECUTE_DQ_RUN();
DROP VIEW            IF EXISTS DMF_DB.PUBLIC.VW_DQ_LATEST;

-- 3. Role and warehouse
DROP ROLE      IF EXISTS DQ_MCP_READ_ROLE;
DROP WAREHOUSE IF EXISTS DQ_WH;

-- 4. Verify: each should return zero rows
SHOW SECURITY INTEGRATIONS LIKE 'MCP_DEMO_OAUTH_INT';
SHOW ROLES LIKE 'DQ_MCP_READ_ROLE';
SHOW WAREHOUSES LIKE 'DQ_WH';
SHOW VIEWS LIKE 'VW_DQ_LATEST' IN SCHEMA DMF_DB.PUBLIC;
