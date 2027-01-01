/* =====================================================================================================
   F08 · 01_lab.sql : FinCore RBAC model
   -----------------------------------------------------------------------------------------------------
   ROLE DESIGN
     Access roles (AR_*) = privileges on ONE thing. Functional roles (FR_*) = a job, built from access roles.

     FR_ANALYST        -> AR_ANALYTICS_R, AR_WH_BI
     FR_DATA_ENGINEER  -> AR_RAW_RW, AR_CORE_RW, AR_ANALYTICS_RW, AR_ADMIN_RW, AR_WH_LOAD, AR_WH_TRANSFORM, AR_WH_BI
     FR_AUDITOR        -> AR_RAW_R, AR_CORE_R, AR_ANALYTICS_R, AR_WH_ADMIN, + SNOWFLAKE governance/usage viewer
     FR_INGEST_SVC     -> AR_RAW_RW, AR_WH_LOAD
     All FR_*          -> SYSADMIN   (so SYSADMIN can still manage everything the FR roles own)
     AR_<L>_RW         -> inherits AR_<L>_R

     FINCORE_SRC is deliberately left out: it stands in for source systems nobody should query.
   ===================================================================================================== */


/* =====================================================================================================
   STEP 0: SYSADMIN must own the FinCore databases and schemas
   -----------------------------------------------------------------------------------------------------
   Section 5 (YOUR TURN 2) and 02_break_fix.sql run as SYSADMIN and need to own the schemas. Check the
   "owner" column first. If any FINCORE_* database says ACCOUNTADMIN (because F01 ran as ACCOUNTADMIN),
   run the GRANTs below once. If all say SYSADMIN, skip them.
   ===================================================================================================== */
SHOW DATABASES LIKE 'FINCORE%';

-- USE ROLE ACCOUNTADMIN;
-- GRANT OWNERSHIP ON DATABASE FINCORE_RAW       TO ROLE SYSADMIN COPY CURRENT GRANTS;
-- GRANT OWNERSHIP ON DATABASE FINCORE_CORE      TO ROLE SYSADMIN COPY CURRENT GRANTS;
-- GRANT OWNERSHIP ON DATABASE FINCORE_ANALYTICS TO ROLE SYSADMIN COPY CURRENT GRANTS;
-- GRANT OWNERSHIP ON DATABASE FINCORE_ADMIN     TO ROLE SYSADMIN COPY CURRENT GRANTS;
-- GRANT OWNERSHIP ON ALL SCHEMAS IN DATABASE FINCORE_RAW       TO ROLE SYSADMIN COPY CURRENT GRANTS;
-- GRANT OWNERSHIP ON ALL SCHEMAS IN DATABASE FINCORE_CORE      TO ROLE SYSADMIN COPY CURRENT GRANTS;
-- GRANT OWNERSHIP ON ALL SCHEMAS IN DATABASE FINCORE_ANALYTICS TO ROLE SYSADMIN COPY CURRENT GRANTS;
-- GRANT OWNERSHIP ON ALL SCHEMAS IN DATABASE FINCORE_ADMIN     TO ROLE SYSADMIN COPY CURRENT GRANTS;


/* =====================================================================================================
   SECTION 1: Create roles (USERADMIN creates roles and users)
   ===================================================================================================== */
USE ROLE USERADMIN;

CREATE ROLE IF NOT EXISTS AR_RAW_R          COMMENT = 'Access: read FINCORE_RAW';
CREATE ROLE IF NOT EXISTS AR_RAW_RW         COMMENT = 'Access: read/write/create in FINCORE_RAW';
CREATE ROLE IF NOT EXISTS AR_CORE_R         COMMENT = 'Access: read FINCORE_CORE';
CREATE ROLE IF NOT EXISTS AR_CORE_RW        COMMENT = 'Access: read/write/create in FINCORE_CORE';
CREATE ROLE IF NOT EXISTS AR_ANALYTICS_R    COMMENT = 'Access: read FINCORE_ANALYTICS';
CREATE ROLE IF NOT EXISTS AR_ANALYTICS_RW   COMMENT = 'Access: read/write/create in FINCORE_ANALYTICS';
CREATE ROLE IF NOT EXISTS AR_ADMIN_RW       COMMENT = 'Access: read/write/create in FINCORE_ADMIN';
CREATE ROLE IF NOT EXISTS AR_WH_LOAD        COMMENT = 'Access: use FC_LOAD_WH';
CREATE ROLE IF NOT EXISTS AR_WH_TRANSFORM   COMMENT = 'Access: use FC_TRANSFORM_WH';
CREATE ROLE IF NOT EXISTS AR_WH_BI          COMMENT = 'Access: use FC_BI_WH';
CREATE ROLE IF NOT EXISTS AR_WH_ADMIN       COMMENT = 'Access: use FC_ADMIN_WH';
CREATE ROLE IF NOT EXISTS AR_TEST_HARNESS   COMMENT = 'Access: call FINCORE_ADMIN.OPS.PERSONA_TEST (lab only)';

CREATE ROLE IF NOT EXISTS FR_ANALYST        COMMENT = 'Function: BI / analyst, ANALYTICS read only';
CREATE ROLE IF NOT EXISTS FR_DATA_ENGINEER  COMMENT = 'Function: builds and owns FinCore data objects';
CREATE ROLE IF NOT EXISTS FR_AUDITOR        COMMENT = 'Function: read everything + account governance views, no writes';
CREATE ROLE IF NOT EXISTS FR_INGEST_SVC     COMMENT = 'Function: ingestion service, writes RAW only';


/* =====================================================================================================
   SECTION 2: Hierarchy (SECURITYADMIN grants)
   ===================================================================================================== */
USE ROLE SECURITYADMIN;

GRANT ROLE AR_RAW_R       TO ROLE AR_RAW_RW;
GRANT ROLE AR_CORE_R      TO ROLE AR_CORE_RW;
GRANT ROLE AR_ANALYTICS_R TO ROLE AR_ANALYTICS_RW;

-- One role per GRANT ROLE statement
GRANT ROLE AR_ANALYTICS_R   TO ROLE FR_ANALYST;
GRANT ROLE AR_WH_BI         TO ROLE FR_ANALYST;

GRANT ROLE AR_RAW_RW        TO ROLE FR_DATA_ENGINEER;
GRANT ROLE AR_CORE_RW       TO ROLE FR_DATA_ENGINEER;
GRANT ROLE AR_ANALYTICS_RW  TO ROLE FR_DATA_ENGINEER;
GRANT ROLE AR_ADMIN_RW      TO ROLE FR_DATA_ENGINEER;
GRANT ROLE AR_WH_LOAD       TO ROLE FR_DATA_ENGINEER;
GRANT ROLE AR_WH_TRANSFORM  TO ROLE FR_DATA_ENGINEER;
GRANT ROLE AR_WH_BI         TO ROLE FR_DATA_ENGINEER;

GRANT ROLE AR_RAW_R         TO ROLE FR_AUDITOR;
GRANT ROLE AR_CORE_R        TO ROLE FR_AUDITOR;
GRANT ROLE AR_ANALYTICS_R   TO ROLE FR_AUDITOR;
GRANT ROLE AR_WH_ADMIN      TO ROLE FR_AUDITOR;

GRANT ROLE AR_RAW_RW        TO ROLE FR_INGEST_SVC;
GRANT ROLE AR_WH_LOAD       TO ROLE FR_INGEST_SVC;

GRANT ROLE AR_TEST_HARNESS  TO ROLE FR_ANALYST;
GRANT ROLE AR_TEST_HARNESS  TO ROLE FR_DATA_ENGINEER;
GRANT ROLE AR_TEST_HARNESS  TO ROLE FR_AUDITOR;
GRANT ROLE AR_TEST_HARNESS  TO ROLE FR_INGEST_SVC;

GRANT ROLE FR_ANALYST       TO ROLE SYSADMIN;
GRANT ROLE FR_DATA_ENGINEER TO ROLE SYSADMIN;
GRANT ROLE FR_AUDITOR       TO ROLE SYSADMIN;
GRANT ROLE FR_INGEST_SVC    TO ROLE SYSADMIN;


/* =====================================================================================================
   SECTION 3: Warehouses
   ===================================================================================================== */
GRANT USAGE ON WAREHOUSE FC_LOAD_WH      TO ROLE AR_WH_LOAD;
GRANT USAGE ON WAREHOUSE FC_TRANSFORM_WH TO ROLE AR_WH_TRANSFORM;
GRANT USAGE ON WAREHOUSE FC_BI_WH        TO ROLE AR_WH_BI;
GRANT USAGE ON WAREHOUSE FC_ADMIN_WH     TO ROLE AR_WH_ADMIN;
-- USAGE = run queries. OPERATE (suspend/resume) and MODIFY (resize) stay with SYSADMIN.


/* =====================================================================================================
   SECTION 4: Layer access roles
   -----------------------------------------------------------------------------------------------------
   NOTE: "ON ALL" covers objects that exist now. "ON FUTURE" covers objects created later.
   You need both, every time.
   ===================================================================================================== */
-- RAW, read
GRANT USAGE  ON DATABASE FINCORE_RAW                         TO ROLE AR_RAW_R;
GRANT USAGE  ON ALL SCHEMAS    IN DATABASE FINCORE_RAW       TO ROLE AR_RAW_R;
GRANT USAGE  ON FUTURE SCHEMAS IN DATABASE FINCORE_RAW       TO ROLE AR_RAW_R;
GRANT SELECT ON ALL TABLES     IN DATABASE FINCORE_RAW       TO ROLE AR_RAW_R;
GRANT SELECT ON FUTURE TABLES  IN DATABASE FINCORE_RAW       TO ROLE AR_RAW_R;
GRANT SELECT ON ALL VIEWS      IN DATABASE FINCORE_RAW       TO ROLE AR_RAW_R;
GRANT SELECT ON FUTURE VIEWS   IN DATABASE FINCORE_RAW       TO ROLE AR_RAW_R;
GRANT SELECT ON FUTURE DYNAMIC TABLES IN DATABASE FINCORE_RAW TO ROLE AR_RAW_R;   -- used from P02

-- RAW, read/write/create (inherits read)
GRANT INSERT, UPDATE, DELETE, TRUNCATE ON ALL TABLES    IN DATABASE FINCORE_RAW TO ROLE AR_RAW_RW;
GRANT INSERT, UPDATE, DELETE, TRUNCATE ON FUTURE TABLES IN DATABASE FINCORE_RAW TO ROLE AR_RAW_RW;
GRANT USAGE       ON ALL FILE FORMATS    IN DATABASE FINCORE_RAW TO ROLE AR_RAW_RW;
GRANT USAGE       ON FUTURE FILE FORMATS IN DATABASE FINCORE_RAW TO ROLE AR_RAW_RW;
GRANT READ, WRITE ON ALL STAGES          IN DATABASE FINCORE_RAW TO ROLE AR_RAW_RW;
GRANT READ, WRITE ON FUTURE STAGES       IN DATABASE FINCORE_RAW TO ROLE AR_RAW_RW;
GRANT CREATE TABLE, CREATE VIEW, CREATE DYNAMIC TABLE, CREATE STAGE, CREATE FILE FORMAT, CREATE PIPE,
      CREATE STREAM, CREATE TASK, CREATE PROCEDURE, CREATE FUNCTION, CREATE SEQUENCE
      ON ALL SCHEMAS    IN DATABASE FINCORE_RAW TO ROLE AR_RAW_RW;
GRANT CREATE TABLE, CREATE VIEW, CREATE DYNAMIC TABLE, CREATE STAGE, CREATE FILE FORMAT, CREATE PIPE,
      CREATE STREAM, CREATE TASK, CREATE PROCEDURE, CREATE FUNCTION, CREATE SEQUENCE
      ON FUTURE SCHEMAS IN DATABASE FINCORE_RAW TO ROLE AR_RAW_RW;

-- YOUR TURN 1: you'd have to repeat the RAW block for CORE and ANALYTICS (and the RW part for ADMIN).
--   Copy-paste is how access models drift. Write ONE Snowflake Scripting block (EXECUTE IMMEDIATE $$ ... $$)
--   that loops over the layers CORE and ANALYTICS and runs the same grants with the database and role names
--   built from the layer name. Then give AR_ADMIN_RW the read + RW grants on FINCORE_ADMIN.
--   Hint: a cursor over  SELECT COLUMN1 AS LAYER FROM VALUES ('CORE'), ('ANALYTICS')  and
--         EXECUTE IMMEDIATE 'GRANT ... ON DATABASE FINCORE_' || rec.LAYER || ' TO ROLE AR_' || rec.LAYER || '_R';



/* =====================================================================================================
   SECTION 5: Ownership and managed access
   -----------------------------------------------------------------------------------------------------
   NOTE: Databases and schemas stay owned by SYSADMIN (the platform team). Objects inside them move to
   FR_DATA_ENGINEER, the role that will build and replace them from the Practitioner stage on. COPY CURRENT GRANTS keeps
   the grants you made in section 4. In a MANAGED ACCESS schema, object owners can't grant access to their
   objects: only the schema owner or a role with MANAGE GRANTS can. That stops ad hoc sharing of curated data.
   ===================================================================================================== */
GRANT OWNERSHIP ON ALL TABLES      IN DATABASE FINCORE_RAW TO ROLE FR_DATA_ENGINEER COPY CURRENT GRANTS;
GRANT OWNERSHIP ON ALL STAGES      IN DATABASE FINCORE_RAW TO ROLE FR_DATA_ENGINEER COPY CURRENT GRANTS;
GRANT OWNERSHIP ON ALL FILE FORMATS IN DATABASE FINCORE_RAW TO ROLE FR_DATA_ENGINEER COPY CURRENT GRANTS;
GRANT OWNERSHIP ON ALL VIEWS       IN DATABASE FINCORE_CORE TO ROLE FR_DATA_ENGINEER COPY CURRENT GRANTS;
GRANT OWNERSHIP ON ALL TABLES      IN DATABASE FINCORE_ANALYTICS TO ROLE FR_DATA_ENGINEER COPY CURRENT GRANTS;
GRANT OWNERSHIP ON ALL TABLES      IN DATABASE FINCORE_ADMIN TO ROLE FR_DATA_ENGINEER COPY CURRENT GRANTS;
GRANT OWNERSHIP ON ALL PROCEDURES  IN DATABASE FINCORE_ADMIN TO ROLE FR_DATA_ENGINEER COPY CURRENT GRANTS;
-- Engineers also read the source simulation to build pipelines in the Practitioner stage (on a real project they would not)
GRANT USAGE ON DATABASE FINCORE_SRC TO ROLE FR_DATA_ENGINEER;
GRANT USAGE ON SCHEMA FINCORE_SRC.CORE_BANKING TO ROLE FR_DATA_ENGINEER;
GRANT SELECT ON ALL TABLES IN SCHEMA FINCORE_SRC.CORE_BANKING TO ROLE FR_DATA_ENGINEER;

-- YOUR TURN 2: as SYSADMIN (the schema owner), make every schema in FINCORE_CORE and FINCORE_ANALYTICS a
--   managed access schema. Then, as SECURITYADMIN, check with SHOW SCHEMAS IN DATABASE FINCORE_CORE ("options" column).



/* =====================================================================================================
   SECTION 6: Auditor reads account governance views; service user with a key pair
   ===================================================================================================== */
USE ROLE ACCOUNTADMIN;     -- granting SNOWFLAKE database roles needs ACCOUNTADMIN
GRANT DATABASE ROLE SNOWFLAKE.GOVERNANCE_VIEWER TO ROLE FR_AUDITOR;   -- ACCESS_HISTORY, QUERY_HISTORY, policy/tag views
GRANT DATABASE ROLE SNOWFLAKE.USAGE_VIEWER      TO ROLE FR_AUDITOR;   -- metering, storage, warehouse usage

USE ROLE USERADMIN;
CREATE USER IF NOT EXISTS FC_INGEST_SVC
  TYPE              = SERVICE             -- no password, no MFA prompts, can't use the Snowsight UI
  DEFAULT_ROLE      = FR_INGEST_SVC
  DEFAULT_WAREHOUSE = FC_LOAD_WH
  RSA_PUBLIC_KEY    = '<paste the contents of fc_ingest_svc.pub WITHOUT the BEGIN/END lines>'
  COMMENT           = 'FinCore ingestion service (key-pair auth)';

USE ROLE SECURITYADMIN;
GRANT ROLE FR_INGEST_SVC TO USER FC_INGEST_SVC;

-- Test the key pair from your terminal (-- VERIFY flag names with `snow sql --help` for your CLI version):
--   snow sql -q "SELECT CURRENT_USER(), CURRENT_ROLE()" --temporary-connection \
--       --account <your_account> --user FC_INGEST_SVC --authenticator SNOWFLAKE_JWT \
--       --private-key-file ~/.snowflake/keys/fc_ingest_svc.p8
DESC USER FC_INGEST_SVC;   -- look for RSA_PUBLIC_KEY_FP and TYPE = SERVICE


/* =====================================================================================================
   SECTION 7: Test what each persona can really do
   -----------------------------------------------------------------------------------------------------
   NOTE: Reading grants tells you what SHOULD happen. Running statements as each role tells you what DOES.
   PERSONA_TEST is a caller's-rights Python procedure: it runs each test statement with YOUR current role
   and reports ALLOWED / DENIED. Tests use SELECT ... LIMIT 0 and 0-row INSERTs, so nothing changes.
   ===================================================================================================== */
USE ROLE SYSADMIN;
USE WAREHOUSE FC_ADMIN_WH;

-- A table in ANALYTICS for analysts to read
CREATE OR REPLACE TABLE FINCORE_ANALYTICS.REPORTING.DAILY_CHANNEL_SUMMARY AS
SELECT TXN_DATE, CHANNEL, COUNT(*) AS TXNS, SUM(AMOUNT) AS TOTAL_AMOUNT
FROM FINCORE_RAW.CORE_BANKING.TRANSACTIONS
WHERE TXN_DATE >= '2026-10-01'
GROUP BY 1, 2;
-- Created by SYSADMIN after the ownership transfer: hand it over too (the database-level future grants
-- already gave AR_ANALYTICS_R SELECT on it, as you'll see in the tests).
USE ROLE SECURITYADMIN;
GRANT OWNERSHIP ON TABLE FINCORE_ANALYTICS.REPORTING.DAILY_CHANNEL_SUMMARY TO ROLE FR_DATA_ENGINEER COPY CURRENT GRANTS;

USE ROLE SYSADMIN;
CREATE OR REPLACE PROCEDURE FINCORE_ADMIN.OPS.PERSONA_TEST(TESTS STRING)
RETURNS TABLE (PERSONA STRING, TEST STRING, EXPECTED STRING, ACTUAL STRING, RESULT STRING, DETAIL STRING)
LANGUAGE PYTHON
RUNTIME_VERSION = '3.11'
PACKAGES = ('snowflake-snowpark-python')
HANDLER = 'run'
EXECUTE AS CALLER
AS
$$
import json

def run(session, tests):
    persona = session.sql("SELECT CURRENT_ROLE()").collect()[0][0]
    rows = []
    for t in json.loads(tests):
        try:
            session.sql(t["sql"]).collect()
            actual, detail = "ALLOWED", ""
        except Exception as e:
            msg = str(e)
            denied = any(s in msg for s in ("not authorized", "Insufficient privileges", "does not exist"))
            actual, detail = ("DENIED" if denied else "ERROR"), msg[:300]
        rows.append((persona, t["name"], t["expect"], actual,
                     "PASS" if actual == t["expect"] else "FAIL", detail))
    return session.create_dataframe(
        rows, schema=["PERSONA", "TEST", "EXPECTED", "ACTUAL", "RESULT", "DETAIL"])
$$;

USE ROLE SECURITYADMIN;
GRANT OWNERSHIP ON PROCEDURE FINCORE_ADMIN.OPS.PERSONA_TEST(STRING) TO ROLE FR_DATA_ENGINEER COPY CURRENT GRANTS;
GRANT USAGE ON DATABASE FINCORE_ADMIN                         TO ROLE AR_TEST_HARNESS;
GRANT USAGE ON SCHEMA FINCORE_ADMIN.OPS                       TO ROLE AR_TEST_HARNESS;
GRANT USAGE ON PROCEDURE FINCORE_ADMIN.OPS.PERSONA_TEST(STRING) TO ROLE AR_TEST_HARNESS;
GRANT USAGE ON WAREHOUSE FC_ADMIN_WH TO ROLE AR_TEST_HARNESS;      -- the Python procedure needs a warehouse

-- Let yourself switch into each persona
SET ME = CURRENT_USER();
GRANT ROLE FR_ANALYST       TO USER IDENTIFIER($ME);
GRANT ROLE FR_DATA_ENGINEER TO USER IDENTIFIER($ME);
GRANT ROLE FR_AUDITOR       TO USER IDENTIFIER($ME);
GRANT ROLE FR_INGEST_SVC    TO USER IDENTIFIER($ME);

-- Try it as an analyst
USE ROLE FR_ANALYST;
USE WAREHOUSE FC_ADMIN_WH;
CALL FINCORE_ADMIN.OPS.PERSONA_TEST($$[
  {"name": "read ANALYTICS",  "expect": "ALLOWED", "sql": "SELECT * FROM FINCORE_ANALYTICS.REPORTING.DAILY_CHANNEL_SUMMARY LIMIT 0"},
  {"name": "read RAW PII",    "expect": "DENIED",  "sql": "SELECT * FROM FINCORE_RAW.CRM.CUSTOMERS LIMIT 0"}
]$$);

-- YOUR TURN 3: write test lists for FR_DATA_ENGINEER, FR_AUDITOR and FR_INGEST_SVC that check every line of
--   the ticket (read, write, denied). Run each one as that role. All rows must say PASS.
--   (03_prove.sql has the official lists; write your own first.)



USE ROLE SYSADMIN;
-- Next: 02_break_fix.sql
