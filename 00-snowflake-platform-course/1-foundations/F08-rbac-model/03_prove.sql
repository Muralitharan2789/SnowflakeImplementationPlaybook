/* =====================================================================================================
   F08 · 03_prove.sql : run top to bottom in ONE session. The final query must show all PASS.
   (Session variables carry each persona's result across the role switches.)
   Note: PERSONA_TEST counts "does not exist" as DENIED, so a typo in a test can look like a pass.
   If a DENIED result surprises you, read the DETAIL column.
   ===================================================================================================== */

-- ---------- Persona: analyst ----------
USE ROLE FR_ANALYST;
USE WAREHOUSE FC_ADMIN_WH;
CALL FINCORE_ADMIN.OPS.PERSONA_TEST($$[
  {"name": "read ANALYTICS.REPORTING",   "expect": "ALLOWED", "sql": "SELECT * FROM FINCORE_ANALYTICS.REPORTING.DAILY_CHANNEL_SUMMARY LIMIT 0"},
  {"name": "read ANALYTICS.FINANCE",     "expect": "ALLOWED", "sql": "SELECT * FROM FINCORE_ANALYTICS.FINANCE.MONTHLY_PNL LIMIT 0"},
  {"name": "read CORE",                  "expect": "DENIED",  "sql": "SELECT * FROM FINCORE_CORE.CARDS.CARD_EVENTS LIMIT 0"},
  {"name": "read RAW PII",               "expect": "DENIED",  "sql": "SELECT * FROM FINCORE_RAW.CRM.CUSTOMERS LIMIT 0"},
  {"name": "write ANALYTICS",            "expect": "DENIED",  "sql": "INSERT INTO FINCORE_ANALYTICS.REPORTING.DAILY_CHANNEL_SUMMARY SELECT * FROM FINCORE_ANALYTICS.REPORTING.DAILY_CHANNEL_SUMMARY WHERE 1=0"}
]$$);
SET P_ANALYST = (SELECT COUNT_IF(RESULT <> 'PASS') FROM TABLE(RESULT_SCAN(LAST_QUERY_ID())));

-- ---------- Persona: data engineer ----------
USE ROLE FR_DATA_ENGINEER;
USE WAREHOUSE FC_ADMIN_WH;
CALL FINCORE_ADMIN.OPS.PERSONA_TEST($$[
  {"name": "read RAW",                   "expect": "ALLOWED", "sql": "SELECT * FROM FINCORE_RAW.CRM.CUSTOMERS LIMIT 0"},
  {"name": "write RAW",                  "expect": "ALLOWED", "sql": "INSERT INTO FINCORE_RAW.CRM.CUSTOMERS SELECT * FROM FINCORE_RAW.CRM.CUSTOMERS WHERE 1=0"},
  {"name": "read CORE",                  "expect": "ALLOWED", "sql": "SELECT * FROM FINCORE_CORE.CARDS.CARD_EVENTS LIMIT 0"},
  {"name": "write ANALYTICS",            "expect": "ALLOWED", "sql": "INSERT INTO FINCORE_ANALYTICS.REPORTING.DAILY_CHANNEL_SUMMARY SELECT * FROM FINCORE_ANALYTICS.REPORTING.DAILY_CHANNEL_SUMMARY WHERE 1=0"},
  {"name": "read source simulation",     "expect": "ALLOWED", "sql": "SELECT * FROM FINCORE_SRC.CORE_BANKING.BRANCHES LIMIT 0"}
]$$);
SET P_ENGINEER = (SELECT COUNT_IF(RESULT <> 'PASS') FROM TABLE(RESULT_SCAN(LAST_QUERY_ID())));

-- ---------- Persona: auditor ----------
USE ROLE FR_AUDITOR;
USE WAREHOUSE FC_ADMIN_WH;
CALL FINCORE_ADMIN.OPS.PERSONA_TEST($$[
  {"name": "read RAW",                   "expect": "ALLOWED", "sql": "SELECT * FROM FINCORE_RAW.CRM.CUSTOMERS LIMIT 0"},
  {"name": "read CORE",                  "expect": "ALLOWED", "sql": "SELECT * FROM FINCORE_CORE.CARDS.CARD_EVENTS LIMIT 0"},
  {"name": "read ANALYTICS",             "expect": "ALLOWED", "sql": "SELECT * FROM FINCORE_ANALYTICS.REPORTING.DAILY_CHANNEL_SUMMARY LIMIT 0"},
  {"name": "read ACCESS_HISTORY",        "expect": "ALLOWED", "sql": "SELECT * FROM SNOWFLAKE.ACCOUNT_USAGE.ACCESS_HISTORY LIMIT 0"},
  {"name": "write RAW",                  "expect": "DENIED",  "sql": "INSERT INTO FINCORE_RAW.CRM.CUSTOMERS SELECT * FROM FINCORE_RAW.CRM.CUSTOMERS WHERE 1=0"},
  {"name": "read source simulation",     "expect": "DENIED",  "sql": "SELECT * FROM FINCORE_SRC.CORE_BANKING.BRANCHES LIMIT 0"}
]$$);
SET P_AUDITOR = (SELECT COUNT_IF(RESULT <> 'PASS') FROM TABLE(RESULT_SCAN(LAST_QUERY_ID())));

-- ---------- Persona: ingestion service ----------
USE ROLE FR_INGEST_SVC;
USE WAREHOUSE FC_ADMIN_WH;
CALL FINCORE_ADMIN.OPS.PERSONA_TEST($$[
  {"name": "write RAW",                  "expect": "ALLOWED", "sql": "INSERT INTO FINCORE_RAW.CRM.CUSTOMERS SELECT * FROM FINCORE_RAW.CRM.CUSTOMERS WHERE 1=0"},
  {"name": "read CORE",                  "expect": "DENIED",  "sql": "SELECT * FROM FINCORE_CORE.CARDS.CARD_EVENTS LIMIT 0"},
  {"name": "read ANALYTICS",             "expect": "DENIED",  "sql": "SELECT * FROM FINCORE_ANALYTICS.REPORTING.DAILY_CHANNEL_SUMMARY LIMIT 0"}
]$$);
SET P_INGEST = (SELECT COUNT_IF(RESULT <> 'PASS') FROM TABLE(RESULT_SCAN(LAST_QUERY_ID())));

-- ---------- Structure checks ----------
USE ROLE SECURITYADMIN;
USE WAREHOUSE FC_ADMIN_WH;
SHOW GRANTS TO ROLE FR_ANALYST;
SET DIRECT_GRANTS_ANALYST = (SELECT COUNT(*) FROM TABLE(RESULT_SCAN(LAST_QUERY_ID())) WHERE "granted_on" <> 'ROLE');
SHOW GRANTS OF ROLE FR_DATA_ENGINEER;
SET ENGINEER_UNDER_SYSADMIN = (SELECT COUNT(*) FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()))
                               WHERE "granted_to" = 'ROLE' AND "grantee_name" = 'SYSADMIN');
SHOW FUTURE GRANTS IN SCHEMA FINCORE_ANALYTICS.FINANCE;
SET FINANCE_FUTURE_FOR_R = (SELECT COUNT(*) FROM TABLE(RESULT_SCAN(LAST_QUERY_ID())));   -- see the check below

USE ROLE SYSADMIN;
SHOW SCHEMAS IN DATABASE FINCORE_ANALYTICS;
SET UNMANAGED_ANALYTICS = (SELECT COUNT(*) FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()))
                           WHERE "name" <> 'INFORMATION_SCHEMA' AND COALESCE("options", '') NOT ILIKE '%MANAGED ACCESS%');
SHOW SCHEMAS IN DATABASE FINCORE_CORE;
SET UNMANAGED_CORE = (SELECT COUNT(*) FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()))
                      WHERE "name" <> 'INFORMATION_SCHEMA' AND COALESCE("options", '') NOT ILIKE '%MANAGED ACCESS%');
SET RAW_NOT_OWNED = (SELECT COUNT(*) FROM FINCORE_RAW.INFORMATION_SCHEMA.TABLES
                     WHERE TABLE_SCHEMA <> 'INFORMATION_SCHEMA' AND TABLE_OWNER <> 'FR_DATA_ENGINEER');

USE ROLE USERADMIN;
DESC USER FC_INGEST_SVC;
SET SVC_OK = (SELECT COUNT(*) FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()))
              WHERE ("property" = 'TYPE' AND "value" = 'SERVICE')
                 OR ("property" = 'RSA_PUBLIC_KEY_FP' AND "value" IS NOT NULL AND "value" <> 'null')
                 OR ("property" = 'DEFAULT_ROLE' AND "value" = 'FR_INGEST_SVC'));

-- ---------- Summary ----------
USE ROLE SYSADMIN;
USE WAREHOUSE FC_ADMIN_WH;
SELECT 'C6 analyst persona tests'                AS CHECK_NAME, IFF($P_ANALYST  = 0, 'PASS', 'FAIL') AS RESULT UNION ALL
SELECT 'C6 data engineer persona tests',                       IFF($P_ENGINEER = 0, 'PASS', 'FAIL') UNION ALL
SELECT 'C6 auditor persona tests (incl. ACCESS_HISTORY)',      IFF($P_AUDITOR  = 0, 'PASS', 'FAIL') UNION ALL
SELECT 'C6 ingestion service persona tests',                   IFF($P_INGEST   = 0, 'PASS', 'FAIL') UNION ALL
SELECT 'C1 FR_DATA_ENGINEER rolls up to SYSADMIN',             IFF($ENGINEER_UNDER_SYSADMIN = 1, 'PASS', 'FAIL') UNION ALL
SELECT 'C3 every RAW table owned by FR_DATA_ENGINEER',         IFF($RAW_NOT_OWNED = 0, 'PASS', 'FAIL') UNION ALL
SELECT 'C3 CORE schemas are managed access',                   IFF($UNMANAGED_CORE = 0, 'PASS', 'FAIL') UNION ALL
SELECT 'C3 ANALYTICS schemas are managed access',              IFF($UNMANAGED_ANALYTICS = 0, 'PASS', 'FAIL') UNION ALL
SELECT 'C5 FC_INGEST_SVC is SERVICE, has key, default role',   IFF($SVC_OK = 3, 'PASS', 'FAIL') UNION ALL
SELECT 'C7 no direct object grants on FR_ANALYST',             IFF($DIRECT_GRANTS_ANALYST = 0, 'PASS', 'FAIL') UNION ALL
SELECT 'C7 no schema-level future grants left in FINANCE (db-level ones apply)', IFF($FINANCE_FUTURE_FOR_R = 0, 'PASS', 'FAIL');
-- If you fixed ticket 1 by ADDING schema-level future grants for AR_ANALYTICS_R instead of removing the
-- RW one, the last check fails, but your fix still works. Justify your choice in the lesson worksheet and move on.
