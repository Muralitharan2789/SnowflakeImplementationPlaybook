/* F08 solutions: try first, then compare. */

-- ===== YOUR TURN 1: one loop for every layer =====
-- Trick: build the statement list in SQL (layers × templates), then loop and execute.
-- ADMIN has only an RW role, so its "read" grants go to AR_ADMIN_RW too.
USE ROLE SECURITYADMIN;
EXECUTE IMMEDIATE $$
DECLARE
  stmt STRING;
  n    INTEGER DEFAULT 0;
  c1 CURSOR FOR
    WITH layers AS (
      SELECT COLUMN1 AS DB, COLUMN2 AS R, COLUMN3 AS RW FROM VALUES
        ('FINCORE_CORE',      'AR_CORE_R',      'AR_CORE_RW'),
        ('FINCORE_ANALYTICS', 'AR_ANALYTICS_R', 'AR_ANALYTICS_RW'),
        ('FINCORE_ADMIN',     'AR_ADMIN_RW',    'AR_ADMIN_RW')
    ), tmpl AS (
      SELECT COLUMN1 AS T FROM VALUES
        ('GRANT USAGE ON DATABASE {DB} TO ROLE {R}'),
        ('GRANT USAGE ON ALL SCHEMAS IN DATABASE {DB} TO ROLE {R}'),
        ('GRANT USAGE ON FUTURE SCHEMAS IN DATABASE {DB} TO ROLE {R}'),
        ('GRANT SELECT ON ALL TABLES IN DATABASE {DB} TO ROLE {R}'),
        ('GRANT SELECT ON FUTURE TABLES IN DATABASE {DB} TO ROLE {R}'),
        ('GRANT SELECT ON ALL VIEWS IN DATABASE {DB} TO ROLE {R}'),
        ('GRANT SELECT ON FUTURE VIEWS IN DATABASE {DB} TO ROLE {R}'),
        ('GRANT SELECT ON FUTURE DYNAMIC TABLES IN DATABASE {DB} TO ROLE {R}'),
        ('GRANT INSERT, UPDATE, DELETE, TRUNCATE ON ALL TABLES IN DATABASE {DB} TO ROLE {RW}'),
        ('GRANT INSERT, UPDATE, DELETE, TRUNCATE ON FUTURE TABLES IN DATABASE {DB} TO ROLE {RW}'),
        ('GRANT USAGE ON ALL FILE FORMATS IN DATABASE {DB} TO ROLE {RW}'),
        ('GRANT USAGE ON FUTURE FILE FORMATS IN DATABASE {DB} TO ROLE {RW}'),
        ('GRANT READ, WRITE ON ALL STAGES IN DATABASE {DB} TO ROLE {RW}'),
        ('GRANT READ, WRITE ON FUTURE STAGES IN DATABASE {DB} TO ROLE {RW}'),
        ('GRANT CREATE TABLE, CREATE VIEW, CREATE DYNAMIC TABLE, CREATE STAGE, CREATE FILE FORMAT, CREATE PIPE, CREATE STREAM, CREATE TASK, CREATE PROCEDURE, CREATE FUNCTION, CREATE SEQUENCE ON ALL SCHEMAS IN DATABASE {DB} TO ROLE {RW}'),
        ('GRANT CREATE TABLE, CREATE VIEW, CREATE DYNAMIC TABLE, CREATE STAGE, CREATE FILE FORMAT, CREATE PIPE, CREATE STREAM, CREATE TASK, CREATE PROCEDURE, CREATE FUNCTION, CREATE SEQUENCE ON FUTURE SCHEMAS IN DATABASE {DB} TO ROLE {RW}')
    )
    SELECT REPLACE(REPLACE(REPLACE(T, '{DB}', DB), '{RW}', RW), '{R}', R) AS STMT
    FROM layers, tmpl;
BEGIN
  FOR rec IN c1 DO
    stmt := rec.STMT;
    EXECUTE IMMEDIATE :stmt;
    n := n + 1;
  END FOR;
  RETURN n || ' grants applied';
END;
$$;
-- Why this matters: the layer list and the privilege list are now DATA. In P10 you'll move this into
-- Terraform or a deployment script, and adding a layer becomes a one-line change.

-- ===== YOUR TURN 2 =====
USE ROLE SYSADMIN;
ALTER SCHEMA FINCORE_CORE.BANKING         ENABLE MANAGED ACCESS;
ALTER SCHEMA FINCORE_CORE.CARDS           ENABLE MANAGED ACCESS;
ALTER SCHEMA FINCORE_ANALYTICS.REPORTING  ENABLE MANAGED ACCESS;
SHOW SCHEMAS IN DATABASE FINCORE_CORE;    -- "options" column shows MANAGED ACCESS

-- ===== YOUR TURN 3 =====
-- Same lists as 03_prove.sql. Run each as its role, e.g.:
USE ROLE FR_AUDITOR;
USE WAREHOUSE FC_ADMIN_WH;
CALL FINCORE_ADMIN.OPS.PERSONA_TEST($$[
  {"name": "read RAW",            "expect": "ALLOWED", "sql": "SELECT * FROM FINCORE_RAW.CRM.CUSTOMERS LIMIT 0"},
  {"name": "read ACCESS_HISTORY", "expect": "ALLOWED", "sql": "SELECT * FROM SNOWFLAKE.ACCOUNT_USAGE.ACCESS_HISTORY LIMIT 0"},
  {"name": "write RAW",           "expect": "DENIED",  "sql": "INSERT INTO FINCORE_RAW.CRM.CUSTOMERS SELECT * FROM FINCORE_RAW.CRM.CUSTOMERS WHERE 1=0"}
]$$);

-- ===== Break/fix: investigate =====
USE ROLE SECURITYADMIN;
SHOW FUTURE GRANTS IN SCHEMA FINCORE_ANALYTICS.FINANCE;     -- a schema-level future grant (to AR_ANALYTICS_RW) exists
SHOW FUTURE GRANTS IN DATABASE FINCORE_ANALYTICS;           -- the db-level one for AR_ANALYTICS_R is there too...
-- ...but schema-level future grants OVERRIDE database-level ones for that schema. Once the schema had its
-- own future grant, the database-level grants were ignored there, so MONTHLY_PNL got SELECT only for RW.
SHOW GRANTS ON TABLE FINCORE_ANALYTICS.FINANCE.MONTHLY_PNL;
SHOW GRANTS TO ROLE FR_ANALYST;                              -- ticket 2: direct USAGE/SELECT grants on RAW

-- ===== Break/fix: fix ticket 1 =====
REVOKE SELECT ON FUTURE TABLES IN SCHEMA FINCORE_ANALYTICS.FINANCE FROM ROLE AR_ANALYTICS_RW;
-- Db-level future grants now apply to FINANCE again, but only for NEW tables. Fix the existing one:
GRANT SELECT ON ALL TABLES IN SCHEMA FINCORE_ANALYTICS.FINANCE TO ROLE AR_ANALYTICS_R;
-- (RW inherits R, so engineers lose nothing. The schema-level grant was never needed.)
-- Hand the new table to the owner role like everything else:
GRANT OWNERSHIP ON TABLE FINCORE_ANALYTICS.FINANCE.MONTHLY_PNL TO ROLE FR_DATA_ENGINEER COPY CURRENT GRANTS;

-- ===== Break/fix: fix ticket 2 =====
REVOKE SELECT ON TABLE  FINCORE_RAW.CRM.CUSTOMERS FROM ROLE FR_ANALYST;
REVOKE USAGE  ON SCHEMA FINCORE_RAW.CRM           FROM ROLE FR_ANALYST;
REVOKE USAGE  ON DATABASE FINCORE_RAW             FROM ROLE FR_ANALYST;

-- ===== Break/fix: quarterly audit query =====
-- Real-time version (SHOW per role). ACCOUNT_USAGE.GRANTS_TO_ROLES covers all roles in one query,
-- but can be up to 2 hours behind. Use that one for the scheduled quarterly report.
USE ROLE ACCOUNTADMIN;     -- or FR_AUDITOR once the delay has passed
SELECT GRANTEE_NAME AS FUNCTIONAL_ROLE, PRIVILEGE, GRANTED_ON, TABLE_CATALOG, TABLE_SCHEMA, NAME, GRANTED_BY, CREATED_ON
FROM SNOWFLAKE.ACCOUNT_USAGE.GRANTS_TO_ROLES
WHERE GRANTEE_NAME LIKE 'FR\\_%' ESCAPE '\\'
  AND GRANTED_ON <> 'ROLE'
  AND GRANTED_ON <> 'DATABASE_ROLE'      -- FR_AUDITOR's SNOWFLAKE database roles are expected
  AND DELETED_ON IS NULL
ORDER BY 1, 3, 4;

/* ===== Skip Test answers =====
Q1. Access roles (privileges on one object set, e.g. AR_RAW_R) are granted to functional roles (a job, e.g.
    FR_ANALYST), which are granted to users and roll up to SYSADMIN. Separate them so privileges are defined once,
    jobs are just combinations, and audits can read "who can do what" from a small number of roles.
Q2. GRANT USAGE ON DATABASE d; USAGE ON ALL + FUTURE SCHEMAS IN DATABASE d; SELECT ON ALL + FUTURE TABLES IN
    DATABASE d; SELECT ON ALL + FUTURE VIEWS IN DATABASE d  (all TO ROLE r).
Q3. Only role B. The schema-level future grant takes precedence and the database-level one is ignored for D.S.
Q4. USERADMIN creates users and roles; SECURITYADMIN grants (MANAGE GRANTS). ACCOUNTADMIN can do everything,
    including billing and account settings. Using it day to day breaks least privilege, puts the most powerful
    session in every script, and hides who did what.
Q5. In a managed access schema, object owners can't grant privileges on their objects; only the schema owner
    or a role with MANAGE GRANTS can. Access decisions are centralised.
*/
