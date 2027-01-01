/* =====================================================================================
   CLEANUP FOR extension-claude-mcp/01_setup.sql
   Run this BEFORE ../99_cleanup.sql. It leaves the data quality lesson itself in place.
   Every DROP uses IF EXISTS, so it is safe to run twice.
   ===================================================================================== */

-- 0. In Claude: Settings > Connectors > remove the Snowflake connector.
--    In Snowflake: if you changed your default role in STEP 7, change it back:
-- ALTER USER <your_user> SET DEFAULT_ROLE = '<previous_role>' DEFAULT_WAREHOUSE = '<previous_warehouse>';

USE ROLE ACCOUNTADMIN;

-- 1. Close the door first: without the integration, no new sign-in is possible.
DROP SECURITY INTEGRATION IF EXISTS DQ_MCP_OAUTH;

-- 2. The AI objects, from the outside in.
DROP MCP SERVER    IF EXISTS DMF_DEMO_DB.DQ.DQ_MCP_SERVER;
DROP AGENT         IF EXISTS DMF_DEMO_DB.DQ.DQ_OPERATIONS_AGENT;
DROP SEMANTIC VIEW IF EXISTS DMF_DEMO_DB.DQ.SV_DATA_QUALITY;
DROP PROCEDURE     IF EXISTS DMF_DEMO_DB.DQ.SP_EXECUTE_DQ_RUN();

-- 3. Account-level objects, which ../99_cleanup.sql does not remove.
DROP ROLE      IF EXISTS DQ_MCP_READ_ROLE;
DROP WAREHOUSE IF EXISTS DQ_WH;

-- 4. Confirm: each should return zero rows.
SHOW SECURITY INTEGRATIONS LIKE 'DQ_MCP_OAUTH';
SHOW ROLES LIKE 'DQ_MCP_READ_ROLE';
SHOW WAREHOUSES LIKE 'DQ_WH';
