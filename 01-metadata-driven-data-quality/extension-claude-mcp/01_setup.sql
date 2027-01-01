/* =====================================================================================
   EXTENSION: ASK CLAUDE ABOUT DATA QUALITY (SEMANTIC VIEW + AGENT + MCP)
   Read first: README.md in this folder.
   Needs the objects from ../01_setup_and_run.sql (run it to at least ACT 7). Do not clean them up yet.

   NOT YET RUN in a Snowflake account. The semantic view, agent and MCP syntax follows the tested
   lessons 11, 14 and 16 of 02-cortex-ai-support-assistant.

     Claude --(OAuth)--> MCP server --> Cortex Agent --+--> Cortex Analyst --> semantic view --> VW_DQ_LATEST
                                                       +--> SP_EXECUTE_DQ_RUN --> RUN_DQ_CHECKS

   Everything Claude can do is limited to what DQ_MCP_READ_ROLE is allowed to do.
   ===================================================================================== */

-- OWNER ROLE: SYSADMIN, the role that owns DMF_DEMO_DB (see ../01_setup_and_run.sql ACT 0). Every object in
-- DMF_DEMO_DB.DQ is created as SYSADMIN. ACCOUNTADMIN is used only for account-level work (Cortex database
-- role, OAuth integration). If you used another role for the main lesson, change every line marked "-- OWNER ROLE".
-- All names are fully qualified, so each statement can be run on its own.


/* -------------------------------------------------------------------------------------
   STEP 1: A SMALL ROLE AND A SMALL WAREHOUSE
   Claude acts as DQ_MCP_READ_ROLE, never as ACCOUNTADMIN. The role starts with nothing.
   ------------------------------------------------------------------------------------- */
USE ROLE USERADMIN;                                  -- roles are created by USERADMIN
CREATE ROLE IF NOT EXISTS DQ_MCP_READ_ROLE;
GRANT ROLE DQ_MCP_READ_ROLE TO ROLE SYSADMIN;        -- OWNER ROLE (so you can test as the small role)

USE ROLE ACCOUNTADMIN;                               -- account-level: SNOWFLAKE database role
GRANT DATABASE ROLE SNOWFLAKE.CORTEX_USER TO ROLE DQ_MCP_READ_ROLE;

USE ROLE SYSADMIN;   -- OWNER ROLE: owns the warehouse and everything below
CREATE WAREHOUSE IF NOT EXISTS DQ_WH
  WAREHOUSE_SIZE = XSMALL AUTO_SUSPEND = 60 AUTO_RESUME = TRUE INITIALLY_SUSPENDED = TRUE;
GRANT USAGE ON WAREHOUSE DQ_WH TO ROLE DQ_MCP_READ_ROLE;
USE WAREHOUSE DQ_WH;
USE SCHEMA DMF_DEMO_DB.DQ;
GRANT USAGE ON DATABASE DMF_DEMO_DB    TO ROLE DQ_MCP_READ_ROLE;
GRANT USAGE ON SCHEMA   DMF_DEMO_DB.DQ TO ROLE DQ_MCP_READ_ROLE;

-- Sanity check: one row per rule. If every row says NOT_RUN: CALL DQ.RUN_DQ_CHECKS('MANUAL');
SELECT RULE_ID, TABLE_NAME, QUALITY_STATUS, MEASUREMENT_TIME FROM DMF_DEMO_DB.DQ.VW_DQ_LATEST ORDER BY RULE_ID;


/* -------------------------------------------------------------------------------------
   STEP 2: SEMANTIC VIEW
   Cortex Analyst turns English into SQL, but it has to know your words. "Failing" is defined ONCE
   here (QUALITY_STATUS = 'ISSUE'), so every answer uses the same definition.
   There is no "total of all measured values" on purpose: one rule counts rows, another returns a
   percentage and another returns seconds, so their sum means nothing.
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE SEMANTIC VIEW DMF_DEMO_DB.DQ.SV_DATA_QUALITY

  TABLES (
    checks AS DMF_DEMO_DB.DQ.VW_DQ_LATEST PRIMARY KEY (RULE_ID)
      WITH SYNONYMS ('rules', 'data quality checks') COMMENT = 'Latest result of each active rule, one row per rule'
  )

  FACTS (
    checks.measured_value AS METRIC_COUNT
      COMMENT = 'Number the check returned. The unit depends on the rule: rows, percent or seconds. Never add up different rules'
  )

  DIMENSIONS (
    checks.rule_code AS RULE_ID COMMENT = 'Short rule code, for example ORD_CUSTOMER_FK',
    checks.rule_title AS RULE_NAME COMMENT = 'Rule in plain words',
    checks.checked_table AS TABLE_NAME COMMENT = 'Table that is checked',
    checks.quality_dimension AS DQ_DIMENSION
      COMMENT = 'Completeness, Uniqueness, Validity, Integrity, Consistency, Timeliness or Volume',
    checks.rule_severity AS SEVERITY COMMENT = 'CRITICAL, HIGH, MEDIUM or LOW',
    checks.rule_owner AS OWNER COMMENT = 'Team that must fix it',
    checks.pass_condition AS EXPECTATION COMMENT = 'Condition for a pass, for example VALUE = 0',
    checks.rule_status AS QUALITY_STATUS WITH SYNONYMS = ('result', 'state')
      COMMENT = 'PASS, ISSUE (the check failed), ERROR (the check could not run) or NOT_RUN',
    checks.impact AS BUSINESS_IMPACT COMMENT = 'Why the business should care',
    checks.measured_at AS MEASUREMENT_TIME COMMENT = 'When the rule was last measured'
  )

  METRICS (
    checks.total_rules AS COUNT(RULE_ID) COMMENT = 'Number of active rules',
    checks.passed_rules AS COUNT_IF(QUALITY_STATUS = 'PASS') COMMENT = 'Rules that pass',
    checks.failed_rules AS COUNT_IF(QUALITY_STATUS = 'ISSUE') WITH SYNONYMS = ('issues', 'violations')
      COMMENT = 'Rules that fail',
    checks.not_evaluated_rules AS COUNT_IF(QUALITY_STATUS IN ('ERROR', 'NOT_RUN'))
      COMMENT = 'Rules with no valid result. These are not passes'
  )

  COMMENT = 'Current data quality status per rule';

-- Test it in SQL first. The totals must match VW_DQ_SCORECARD.
SELECT * FROM SEMANTIC_VIEW(
  DMF_DEMO_DB.DQ.SV_DATA_QUALITY
  DIMENSIONS checks.checked_table
  METRICS checks.total_rules, checks.passed_rules, checks.failed_rules, checks.not_evaluated_rules
) ORDER BY CHECKED_TABLE;


/* -------------------------------------------------------------------------------------
   STEP 3: THE ONE ACTION CLAUDE MAY TAKE
   SP_EXECUTE_DQ_RUN wraps RUN_DQ_CHECKS and returns clean JSON. Two different things can go wrong:
     Issues > 0   the checks ran and found bad data. That is a SUCCESSFUL run
     Errors > 0   some checks could not run. That is reported as FAILED

   EXECUTE AS OWNER is deliberate. The procedure runs with the owner's rights, so Claude's role needs
   USAGE on this one procedure and no write access to any table. It takes no input, so there is
   nothing for a caller to inject.
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE PROCEDURE DMF_DEMO_DB.DQ.SP_EXECUTE_DQ_RUN()
RETURNS VARCHAR LANGUAGE JAVASCRIPT EXECUTE AS OWNER AS
$$
try {
  const r = snowflake.execute({sqlText: "CALL DMF_DEMO_DB.DQ.RUN_DQ_CHECKS('CLAUDE')"});
  r.next();
  const summary = r.getColumnValue(1);          // "Run <id> | Rules: 19 | Pass: 4 | Issues: 15 | Errors: 0"
  const m = /Errors:\s*(\d+)/.exec(summary);
  const errors = m ? parseInt(m[1], 10) : -1;   // -1 = could not read the summary, so not a success
  return JSON.stringify({status: errors === 0 ? "SUCCESS" : "FAILED", summary: summary});
} catch (e) {
  return JSON.stringify({status: "FAILED", error: e.message});
}
$$;


/* -------------------------------------------------------------------------------------
   STEP 4: GRANTS, THEN TEST AS THE SMALL ROLE, BEFORE ANY AI IS INVOLVED
   ------------------------------------------------------------------------------------- */
GRANT SELECT ON VIEW          DMF_DEMO_DB.DQ.VW_DQ_LATEST        TO ROLE DQ_MCP_READ_ROLE;
GRANT SELECT ON SEMANTIC VIEW DMF_DEMO_DB.DQ.SV_DATA_QUALITY     TO ROLE DQ_MCP_READ_ROLE;
GRANT USAGE  ON PROCEDURE     DMF_DEMO_DB.DQ.SP_EXECUTE_DQ_RUN() TO ROLE DQ_MCP_READ_ROLE;

USE ROLE DQ_MCP_READ_ROLE;
SELECT COUNT(*) AS RULES FROM DMF_DEMO_DB.DQ.VW_DQ_LATEST;    -- works
CALL DMF_DEMO_DB.DQ.SP_EXECUTE_DQ_RUN();                      -- expect {"status":"SUCCESS", ... "Errors: 0"}
-- This one must FAIL. If it works, the role can do too much:
-- DELETE FROM DMF_DEMO_DB.DQ.DQ_RULES;
USE ROLE SYSADMIN;   -- OWNER ROLE


/* -------------------------------------------------------------------------------------
   STEP 5: THE AGENT: IT CHOOSES THE TOOL
     quality_status   answers questions (reads)
     run_dq_checks    runs the checks (acts)
   The instructions ask for confirmation first. That is a good habit, not a lock: a model can ignore
   it. The real limit is the role from STEP 4.
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE AGENT DMF_DEMO_DB.DQ.DQ_OPERATIONS_AGENT
  COMMENT = 'Answers data quality questions and runs the checks on request'
  FROM SPECIFICATION
$$
models:
  orchestration: auto
orchestration:
  budget:
    seconds: 120
    tokens: 30000
instructions:
  orchestration: "For questions about data quality status, use quality_status. Use run_dq_checks only when the user clearly asks to run the checks, and ask for confirmation first."
  response: "Be brief. Report numbers and statuses exactly as returned. A status of FAILED means some checks could not run: never call that a success. ERROR and NOT_RUN are not passes."
  sample_questions:
    - question: "Which critical rules are failing, and who owns them?"
tools:
  - tool_spec:
      type: cortex_analyst_text_to_sql
      name: quality_status
      description: "Answers questions about the latest data quality results: status, severity, owner and business impact, per rule, table or dimension."
  - tool_spec:
      type: generic
      name: run_dq_checks
      description: "Runs all active data quality checks now and returns a JSON status. It uses compute, so call it only on request."
      input_schema:
        type: object
        properties: {}
tool_resources:
  quality_status:
    semantic_view: DMF_DEMO_DB.DQ.SV_DATA_QUALITY
    execution_environment: {type: warehouse, warehouse: DQ_WH}
  run_dq_checks:
    type: procedure
    identifier: DMF_DEMO_DB.DQ.SP_EXECUTE_DQ_RUN
    execution_environment: {type: warehouse, warehouse: DQ_WH}
$$;
GRANT USAGE ON AGENT DMF_DEMO_DB.DQ.DQ_OPERATIONS_AGENT TO ROLE DQ_MCP_READ_ROLE;

-- Ask it from SQL. Compare the answer with the query below it.
SELECT TRY_PARSE_JSON(SNOWFLAKE.CORTEX.DATA_AGENT_RUN(
  'DMF_DEMO_DB.DQ.DQ_OPERATIONS_AGENT',
  $${"messages": [{"role": "user", "content": [{"type": "text", "text": "Which critical rules are failing, and who owns them?"}]}]}$$
)) AS RESPONSE;
SELECT RULE_NAME, OWNER FROM DMF_DEMO_DB.DQ.VW_DQ_LATEST WHERE SEVERITY = 'CRITICAL' AND QUALITY_STATUS = 'ISSUE';


/* -------------------------------------------------------------------------------------
   STEP 6: THE MCP SERVER: THE DOOR CLAUDE USES
   One tool only: the agent. Claude gets no free SQL.
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE MCP SERVER DMF_DEMO_DB.DQ.DQ_MCP_SERVER
  FROM SPECIFICATION
$$
tools:
  - title: "Data Quality Advisor"
    name: data_quality_advisor
    type: CORTEX_AGENT_RUN
    identifier: DMF_DEMO_DB.DQ.DQ_OPERATIONS_AGENT
    description: "Ask about data quality status, or ask to run the data quality checks."
$$;
GRANT USAGE ON MCP SERVER DMF_DEMO_DB.DQ.DQ_MCP_SERVER TO ROLE DQ_MCP_READ_ROLE;   -- run again after CREATE OR REPLACE

SELECT 'https://' || LOWER(REPLACE(CURRENT_ORGANIZATION_NAME() || '-' || CURRENT_ACCOUNT_NAME(), '_', '-'))
       || '.snowflakecomputing.com/api/v2/databases/DMF_DEMO_DB/schemas/DQ/mcp-servers/DQ_MCP_SERVER' AS MCP_URL;


/* -------------------------------------------------------------------------------------
   STEP 7: SIGN-IN WITH OAUTH
   Claude never sees a password. ALLOWED_ROLES_LIST is the fence: only the small role can be used.
   NOTE: this is an account-level object and needs ACCOUNTADMIN.
   ------------------------------------------------------------------------------------- */
USE ROLE ACCOUNTADMIN;
CREATE SECURITY INTEGRATION IF NOT EXISTS DQ_MCP_OAUTH
  TYPE = OAUTH
  OAUTH_CLIENT = CUSTOM
  ENABLED = TRUE
  OAUTH_CLIENT_TYPE = 'CONFIDENTIAL'
  OAUTH_REDIRECT_URI = 'https://claude.ai/api/mcp/auth_callback'
  OAUTH_USE_SECONDARY_ROLES = NONE
  ALLOWED_ROLES_LIST = ('DQ_MCP_READ_ROLE');

-- Shows the client ID and secret. Copy them straight into Claude; never save the secret in a file.
-- SELECT SYSTEM$SHOW_OAUTH_CLIENT_SECRETS('DQ_MCP_OAUTH');

-- The person who connects needs the role, and the app signs in with their DEFAULT role.
-- Write down the current default first, and set it back when you finish:
-- GRANT ROLE DQ_MCP_READ_ROLE TO USER <your_user>;
-- DESCRIBE USER <your_user>;                                    -- look for DEFAULT_ROLE
-- ALTER USER <your_user> SET DEFAULT_ROLE = 'DQ_MCP_READ_ROLE' DEFAULT_WAREHOUSE = 'DQ_WH';

-- Now follow "Connect Claude" in README.md.
