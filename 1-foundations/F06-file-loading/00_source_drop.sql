/* =====================================================================================================
   F06 · 00_source_drop.sql : simulate the source systems dropping files (run this FIRST)
   -----------------------------------------------------------------------------------------------------
   Unloads data from FINCORE_SRC into an internal stage, the way FinCore's source systems would deliver it:
     crm/customers/2026-12-24/        CSV, gzip, header row, 1,000,000 good rows + 3 bad rows (on purpose)
     core_banking/accounts/2026-12-24/ NDJSON, gzip, 1,500,000 rows
     core_banking/loans/2026-12-24/    Parquet, 300,000 rows
   Safe to re-run (it REMOVEs and rewrites the files). Cost: about 0.05 credits.
   ===================================================================================================== */
USE ROLE SYSADMIN;
USE WAREHOUSE FC_LOAD_WH;

CREATE STAGE IF NOT EXISTS FINCORE_RAW.LANDING.SOURCE_DROP
  COMMENT = 'Internal stage: simulated daily file drops from FinCore source systems';

REMOVE @FINCORE_RAW.LANDING.SOURCE_DROP/crm/customers/2026-12-24/;
REMOVE @FINCORE_RAW.LANDING.SOURCE_DROP/core_banking/accounts/2026-12-24/;
REMOVE @FINCORE_RAW.LANDING.SOURCE_DROP/core_banking/loans/2026-12-24/;

-- Customers: CSV with three deliberately bad rows mixed in
COPY INTO @FINCORE_RAW.LANDING.SOURCE_DROP/crm/customers/2026-12-24/customers_
FROM (
  SELECT CUSTOMER_ID::STRING                          AS CUSTOMER_ID,
         FIRST_NAME, LAST_NAME, EMAIL, PHONE,
         TO_CHAR(DATE_OF_BIRTH, 'YYYY-MM-DD')         AS DATE_OF_BIRTH,
         NATIONAL_ID, CITY, REGION, SEGMENT, KYC_STATUS,
         TO_CHAR(CREATED_AT, 'YYYY-MM-DD HH24:MI:SS') AS CREATED_AT,
         TO_CHAR(UPDATED_AT, 'YYYY-MM-DD HH24:MI:SS') AS UPDATED_AT
  FROM FINCORE_SRC.CORE_BANKING.CUSTOMERS
  UNION ALL   -- bad 1: non-numeric id
  SELECT 'X1000001','Bad','Id','bad.id@example.com','+919000000001','1990-01-01','NID00000001','Pune','WEST','RETAIL','VERIFIED','2026-12-24 10:00:00','2026-12-24 10:00:00'
  UNION ALL   -- bad 2: impossible date
  SELECT '1000002','Bad','Date','bad.date@example.com','+919000000002','1990-02-31','NID00000002','Pune','WEST','RETAIL','VERIFIED','2026-12-24 10:00:00','2026-12-24 10:00:00'
  UNION ALL   -- bad 3: a comma inside an unquoted field = one extra column
  SELECT '1000003','Too','Smith,Jr','too.many@example.com','+919000000003','1990-03-03','NID00000003','Pune','WEST','RETAIL','VERIFIED','2026-12-24 10:00:00','2026-12-24 10:00:00'
)
FILE_FORMAT = (TYPE = CSV COMPRESSION = GZIP FIELD_OPTIONALLY_ENCLOSED_BY = NONE)
HEADER = TRUE
MAX_FILE_SIZE = 16777216;

-- Accounts: one JSON object per line
COPY INTO @FINCORE_RAW.LANDING.SOURCE_DROP/core_banking/accounts/2026-12-24/accounts_
FROM (SELECT OBJECT_CONSTRUCT(*) FROM FINCORE_SRC.CORE_BANKING.ACCOUNTS)
FILE_FORMAT = (TYPE = JSON COMPRESSION = GZIP);

-- Loans: Parquet (column names kept in the file)
COPY INTO @FINCORE_RAW.LANDING.SOURCE_DROP/core_banking/loans/2026-12-24/loans_
FROM (SELECT * FROM FINCORE_SRC.CORE_BANKING.LOANS)
FILE_FORMAT = (TYPE = PARQUET)
HEADER = TRUE;

LIST @FINCORE_RAW.LANDING.SOURCE_DROP;
