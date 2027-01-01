/* =====================================================================================================
   F08 · 02_break_fix.sql : two access tickets
   -----------------------------------------------------------------------------------------------------
   TICKET 1 (from Finance): "The platform team created the new FINANCE schema in ANALYTICS with our MONTHLY_PNL
             table. Analysts get 'does not exist or not authorized'. Everything else in ANALYTICS works."
   TICKET 2 (from Internal Audit): "Our quarterly review found that analysts can read raw customer data,
             including national IDs. This must be closed today, and we want a query we can re-run every
             quarter that would have caught it."

   CHALLENGE (40 min):
     1. Run the setup. Reproduce both problems with PERSONA_TEST as FR_ANALYST.
     2. Find the root cause of each, using SHOW GRANTS / SHOW FUTURE GRANTS (not by reading the setup).
     3. Fix both properly: the fix must also hold for the NEXT table created in FINANCE.
     4. Write the quarterly audit query: list every privilege granted DIRECTLY to a functional role (FR_*)
        that isn't a role grant. It must return zero rows after your fix.
   ===================================================================================================== */

-- ------------------------------ setup: don't read, just run ------------------------------
USE ROLE SYSADMIN;
USE WAREHOUSE FC_ADMIN_WH;
CREATE SCHEMA IF NOT EXISTS FINCORE_ANALYTICS.FINANCE WITH MANAGED ACCESS;

USE ROLE SECURITYADMIN;
GRANT SELECT ON FUTURE TABLES IN SCHEMA FINCORE_ANALYTICS.FINANCE TO ROLE AR_ANALYTICS_RW;

USE ROLE SYSADMIN;
CREATE OR REPLACE TABLE FINCORE_ANALYTICS.FINANCE.MONTHLY_PNL AS
SELECT DATE_TRUNC('month', TXN_DATE) AS MONTH, SUM(IFF(TXN_TYPE = 'CREDIT', AMOUNT, -AMOUNT)) AS NET_FLOW
FROM FINCORE_RAW.CORE_BANKING.TRANSACTIONS GROUP BY 1;

USE ROLE SECURITYADMIN;
GRANT USAGE  ON DATABASE FINCORE_RAW          TO ROLE FR_ANALYST;
GRANT USAGE  ON SCHEMA   FINCORE_RAW.CRM      TO ROLE FR_ANALYST;
GRANT SELECT ON TABLE    FINCORE_RAW.CRM.CUSTOMERS TO ROLE FR_ANALYST;   -- "urgent request, temporary" (six months ago)
-- ------------------------------------------------------------------------------------------

-- 1. Reproduce
USE ROLE FR_ANALYST;
USE WAREHOUSE FC_ADMIN_WH;
CALL FINCORE_ADMIN.OPS.PERSONA_TEST($$[
  {"name": "read FINANCE.MONTHLY_PNL", "expect": "ALLOWED", "sql": "SELECT * FROM FINCORE_ANALYTICS.FINANCE.MONTHLY_PNL LIMIT 0"},
  {"name": "read RAW CUSTOMERS",       "expect": "DENIED",  "sql": "SELECT * FROM FINCORE_RAW.CRM.CUSTOMERS LIMIT 0"}
]$$);

-- 2. Investigate here (as SECURITYADMIN)
USE ROLE SECURITYADMIN;



-- 3. Fix here



-- 4. Quarterly audit query here
