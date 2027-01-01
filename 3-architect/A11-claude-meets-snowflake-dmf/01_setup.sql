/* =====================================================================================
   LESSON 02: CLAUDE MEETS SNOWFLAKE DMF
   Source: https://cloudyard.in/2026/11/claude-meets-snowflake-dmf-ai-takes-action/
   Builds on lesson 01. Run 01_setup_and_run.sql FIRST and keep its objects.

   !! UNTESTED + UNVERIFIED SYNTAX !!  Written from the article's design, not its full code.
   Semantic view, agent, MCP server and OAuth syntax are newer Snowflake features and may differ in
   your release. If a statement errors, compare with the article and current Snowflake docs.

   ARCHITECTURE
     Claude --(OAuth)--> MCP Server --> Cortex Agent --+--> Cortex Analyst --> Semantic View --> view
                                                       `--> stored procedure --> lesson 01 RUN procedure
   Everything Claude can do is limited to what DQ_MCP_READ_ROLE is allowed to do.
   ===================================================================================== */

USE ROLE ACCOUNTADMIN;                 -- needed only to create the integration/role; Claude never uses this role
USE SCHEMA DMF_DB.PUBLIC;

-- A small warehouse for Cortex Analyst and the procedure. Auto-suspends fast to save credits.
CREATE WAREHOUSE IF NOT EXISTS DQ_WH WAREHOUSE_SIZE = XSMALL AUTO_SUSPEND = 60 AUTO_RESUME = TRUE;


/* -------------------------------------------------------------------------------------
   STEP 1: LATEST-RESULT VIEW
   The audit log keeps EVERY measurement. For "what is the status now?" we only want the NEWEST row per
   rule, otherwise the AI would count old runs too.
   QUALIFY ROW_NUMBER() ... = 1 keeps the most recent row per (table, rule).
   QUALITY_STATUS is the business meaning:  count 0 = PASS, count > 0 = ISSUE.
   Rules attached but never measured would show NOT_RUN (we LEFT JOIN from the metadata table).
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE VIEW VW_DQ_LATEST AS
SELECT
  m.TABLE_NAME,
  m.RULE_NAME,
  a.METRIC_COUNT,
  a.MEASUREMENT_TIME,
  CASE WHEN a.MEASUREMENT_TIME IS NULL THEN 'NOT_RUN'
       WHEN a.METRIC_COUNT = 0         THEN 'PASS'
       ELSE 'ISSUE' END AS QUALITY_STATUS
FROM DMF_METADATA m
LEFT JOIN (
  SELECT * FROM DATA_QUALITY_AUDIT_LOG
  QUALIFY ROW_NUMBER() OVER (PARTITION BY TABLE_NAME, RULE_NAME ORDER BY MEASUREMENT_TIME DESC) = 1
) a
  ON a.TABLE_NAME = m.TABLE_NAME AND a.RULE_NAME = m.RULE_NAME
WHERE m.ACTIVE_FLAG = 'Y';

SELECT * FROM VW_DQ_LATEST;   -- sanity check: run lesson 01's CALL RUN_DMFS_MANUALLY() first so there is data


/* -------------------------------------------------------------------------------------
   STEP 2: SEMANTIC VIEW
   Cortex Analyst turns English into SQL, but it needs to know your vocabulary. A semantic view says:
     - DIMENSIONS = things you slice by (table, rule, status, time)
     - METRICS    = numbers you aggregate (how many rules, how many failed...)
   Here "failed" is defined ONCE as QUALITY_STATUS = 'ISSUE', so every answer uses the same definition.
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE SEMANTIC VIEW SV_DATA_QUALITY
  TABLES (
    dq AS DMF_DB.PUBLIC.VW_DQ_LATEST
  )
  DIMENSIONS (
    dq.table_name       AS TABLE_NAME,
    dq.rule_name        AS RULE_NAME,
    dq.quality_status   AS QUALITY_STATUS,
    dq.measurement_time AS MEASUREMENT_TIME
  )
  METRICS (
    dq.total_rules      AS COUNT(*),
    dq.failed_rules     AS COUNT_IF(QUALITY_STATUS = 'ISSUE'),
    dq.passed_rules     AS COUNT_IF(QUALITY_STATUS = 'PASS'),
    dq.total_violations AS SUM(METRIC_COUNT)
  );


/* -------------------------------------------------------------------------------------
   STEP 3: WRAPPER PROCEDURE the AI is allowed to call
   Why a wrapper instead of letting the agent call lesson 01's procedure directly?
     - Returns clean JSON: {"status":"SUCCESS"|"FAILED", ...} so the agent can report the REAL outcome.
     - Reads the summary string "Rules: N | Alerts: N | Failed: N" and treats Failed > 0 as FAILED,
       so a partially failed run is never reported as success.
   EXECUTE AS CALLER: runs with the CALLING ROLE's privileges (so grants in STEP 4 matter).
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE PROCEDURE SP_EXECUTE_DQ_RUN()
RETURNS VARCHAR LANGUAGE JAVASCRIPT EXECUTE AS CALLER AS
$$
try {
  const r = snowflake.execute({sqlText: "CALL DMF_DB.PUBLIC.RUN_DMFS_MANUALLY()"});
  r.next();
  const summary = r.getColumnValue(1);                 // e.g. "Rules: 4 | Alerts: 3 | Failed: 0 "
  const m = /Failed:\s*(\d+)/.exec(summary);           // pull out the failure count
  const failed = m ? parseInt(m[1], 10) : -1;          // -1 = could not parse -> treat as failure
  return JSON.stringify({status: failed === 0 ? "SUCCESS" : "FAILED", summary: summary});
} catch (e) {
  return JSON.stringify({status: "FAILED", error: e.message});
}
$$;


/* -------------------------------------------------------------------------------------
   STEP 4: A DEDICATED LEAST-PRIVILEGE ROLE
   Claude will act as THIS role, never ACCOUNTADMIN. It gets only what the two tools need.
   The article's own first execute attempt FAILED because these grants were missing: the procedures run
   EXECUTE AS CALLER, so the role needs the underlying table privileges too, not just procedure USAGE.
   ------------------------------------------------------------------------------------- */
CREATE ROLE IF NOT EXISTS DQ_MCP_READ_ROLE;
GRANT ROLE DQ_MCP_READ_ROLE TO ROLE ACCOUNTADMIN;      -- lets you test as this role; remove if not wanted

GRANT USAGE ON WAREHOUSE DQ_WH                         TO ROLE DQ_MCP_READ_ROLE;
GRANT USAGE ON DATABASE DMF_DB                         TO ROLE DQ_MCP_READ_ROLE;
GRANT USAGE ON SCHEMA   DMF_DB.PUBLIC                  TO ROLE DQ_MCP_READ_ROLE;

-- READ path: only the semantic view (and its view) need to be readable
GRANT SELECT ON VIEW          DMF_DB.PUBLIC.VW_DQ_LATEST      TO ROLE DQ_MCP_READ_ROLE;
GRANT SELECT ON SEMANTIC VIEW DMF_DB.PUBLIC.SV_DATA_QUALITY   TO ROLE DQ_MCP_READ_ROLE;

-- EXECUTE path: procedures + what lesson 01's RUN procedure touches
GRANT USAGE ON PROCEDURE DMF_DB.PUBLIC.SP_EXECUTE_DQ_RUN()    TO ROLE DQ_MCP_READ_ROLE;
GRANT USAGE ON PROCEDURE DMF_DB.PUBLIC.RUN_DMFS_MANUALLY()    TO ROLE DQ_MCP_READ_ROLE;
GRANT SELECT, UPDATE ON TABLE DMF_DB.PUBLIC.DMF_METADATA          TO ROLE DQ_MCP_READ_ROLE;  -- reads rules, stamps MEASUREMENT_TIME
GRANT INSERT ON TABLE DMF_DB.PUBLIC.DATA_QUALITY_AUDIT_LOG        TO ROLE DQ_MCP_READ_ROLE;
GRANT INSERT ON TABLE DMF_DB.PUBLIC.DATA_QUALITY_ALERTS           TO ROLE DQ_MCP_READ_ROLE;
-- The checks themselves read the data tables and call the custom DMFs, so those need grants too:
GRANT SELECT ON TABLE DMF_DB.PUBLIC.CUSTOMER TO ROLE DQ_MCP_READ_ROLE;
GRANT SELECT ON TABLE DMF_DB.PUBLIC.ORDERS   TO ROLE DQ_MCP_READ_ROLE;
GRANT USAGE ON FUNCTION DMF_DB.PUBLIC.CHECK_HIGH_ACCTBAL(TABLE(NUMBER))         TO ROLE DQ_MCP_READ_ROLE;
GRANT USAGE ON FUNCTION DMF_DB.PUBLIC.CHECK_NEGATIVE_TOTALPRICE(TABLE(NUMBER))  TO ROLE DQ_MCP_READ_ROLE;
-- If a run still fails with "insufficient privileges", read the error: it names the missing object.
-- (Built-in SNOWFLAKE.CORE DMFs may also need the SNOWFLAKE.DATA_METRIC_USER database role; check docs.)

-- Test the wrapper as the restricted role BEFORE involving AI:
USE ROLE DQ_MCP_READ_ROLE;
USE WAREHOUSE DQ_WH;
CALL DMF_DB.PUBLIC.SP_EXECUTE_DQ_RUN();     -- expect {"status":"SUCCESS","summary":"Rules: ... Failed: 0"}
USE ROLE ACCOUNTADMIN;


/* -------------------------------------------------------------------------------------
   STEP 5: CORTEX AGENT: the "brain" that chooses a tool
   Two tools:
     QualityAnalyst   -> answers questions (read) via Cortex Analyst over the semantic view
     ExecuteDQChecks  -> runs the wrapper procedure (action)
   The instructions matter: they tell the agent WHEN to use each tool and to ASK BEFORE RUNNING anything.
   The spec is YAML. Field names follow the article's description; verify against current docs.
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE AGENT DQ_OPERATIONS_AGENT
  FROM SPECIFICATION
  $$
  models:
    orchestration: auto
  instructions:
    response: "Be concise. Report counts and statuses exactly as returned."
    orchestration: >
      For questions about data quality status, use QualityAnalyst.
      Only use ExecuteDQChecks when the user explicitly asks to run the checks, and ask for confirmation first.
      After running, report the status and summary exactly as returned. Never claim success if status is FAILED.
  tools:
    - tool_spec:
        type: cortex_analyst_text_to_sql
        name: QualityAnalyst
        description: Answers questions about the latest data quality results (pass/issue per rule and table).
    - tool_spec:
        type: generic
        name: ExecuteDQChecks
        description: Runs all active data quality checks and returns a JSON status.
        input_schema:
          type: object
          properties: {}
  tool_resources:
    QualityAnalyst:
      semantic_view: DMF_DB.PUBLIC.SV_DATA_QUALITY
      execution_environment:
        type: warehouse
        warehouse: DQ_WH
        query_timeout: 60
    ExecuteDQChecks:
      type: procedure
      identifier: DMF_DB.PUBLIC.SP_EXECUTE_DQ_RUN
      execution_environment:
        type: warehouse
        warehouse: DQ_WH
        query_timeout: 300
  $$;

GRANT USAGE ON AGENT DMF_DB.PUBLIC.DQ_OPERATIONS_AGENT TO ROLE DQ_MCP_READ_ROLE;


/* -------------------------------------------------------------------------------------
   STEP 6: MCP SERVER: the doorway Claude connects to
   MCP (Model Context Protocol) is the standard way an AI app discovers and calls tools.
   Snowflake hosts it as an object. We expose ONE tool, which forwards to the agent.
   Endpoint pattern (fill in your account host):
     https://<account-host>/api/v2/databases/DMF_DB/schemas/PUBLIC/mcp-servers/DQ_MCP_SERVER
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE MCP SERVER DQ_MCP_SERVER
  FROM SPECIFICATION
  $$
  tools:
    - name: "data_quality_advisor"
      type: "CORTEX_AGENT_RUN"
      identifier: "DMF_DB.PUBLIC.DQ_OPERATIONS_AGENT"
      description: "Ask about data quality status, or ask to run the data quality checks."
      title: "Data Quality Advisor"
  $$;

GRANT USAGE ON MCP SERVER DMF_DB.PUBLIC.DQ_MCP_SERVER TO ROLE DQ_MCP_READ_ROLE;


/* -------------------------------------------------------------------------------------
   STEP 7: OAUTH SECURITY INTEGRATION: how Claude proves who it is
   Claude never gets a password. It runs Snowflake's OAuth flow and receives tokens limited to ONE role.
     OAUTH_CLIENT = CUSTOM / CONFIDENTIAL : an app with a client secret (Claude is that app)
     OAUTH_REDIRECT_URI                    : where Snowflake sends Claude back after you approve
     refresh token validity 7776000 s      : 90 days before re-authorising
     ALLOWED / PRE_AUTHORIZED roles        : ONLY DQ_MCP_READ_ROLE can be used. This is your safety fence.
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE SECURITY INTEGRATION MCP_DEMO_OAUTH_INT
  TYPE = OAUTH
  ENABLED = TRUE
  OAUTH_CLIENT = CUSTOM
  OAUTH_CLIENT_TYPE = 'CONFIDENTIAL'
  OAUTH_REDIRECT_URI = 'https://claude.ai/api/mcp/auth_callback'
  OAUTH_ISSUE_REFRESH_TOKENS = TRUE
  OAUTH_REFRESH_TOKEN_VALIDITY = 7776000
  ALLOWED_ROLES_LIST = ('DQ_MCP_READ_ROLE')
  PRE_AUTHORIZED_ROLES_LIST = ('DQ_MCP_READ_ROLE');

-- Get the client ID and secret to paste into Claude. TREAT THE SECRET LIKE A PASSWORD:
-- do not save it in a file, chat, or git. Run this, copy straight into Claude's connector form.
-- SELECT SYSTEM$SHOW_OAUTH_CLIENT_SECRETS('MCP_DEMO_OAUTH_INT');


/* -------------------------------------------------------------------------------------
   STEP 8: CONNECT CLAUDE (done in the claude.ai UI, not SQL)
     1. Settings -> Connectors -> add a custom connector (needs a plan that supports remote MCP).
     2. URL = the MCP endpoint from STEP 6.  Advanced: paste the OAuth client ID and secret.
     3. Approve the Snowflake login. Pick/confirm DQ_MCP_READ_ROLE when prompted.

   STEP 9: TEST
     READ    : "Show me the latest data quality status for CUSTOMER and ORDERS."
               Expect: rules grouped as ISSUE / PASS matching  SELECT * FROM VW_DQ_LATEST;
               Verify Claude's answer against that query. Never trust it unchecked.
     EXECUTE : "Run all active Snowflake data quality checks."
               The agent should ask to confirm, run, then report status + summary.
               Verify in Snowflake:  SELECT * FROM DATA_QUALITY_AUDIT_LOG ORDER BY MEASUREMENT_TIME DESC;
               New rows with a fresh timestamp prove it truly ran.
     If execute fails with a privilege error, add the missing grant in STEP 4 (this is the article's gotcha too).
   ------------------------------------------------------------------------------------- */
