/* =====================================================================================================
   F06 · 01_lab.sql : Load CSV, JSON and Parquet. Run 00_source_drop.sql first.
   ===================================================================================================== */
USE ROLE SYSADMIN;
USE WAREHOUSE FC_LOAD_WH;
USE SCHEMA FINCORE_RAW.LANDING;


/* =====================================================================================================
   SECTION 1: File formats, and look before you load
   -----------------------------------------------------------------------------------------------------
   NOTE: A named file format is a reusable parsing contract. Put them in one schema (LANDING) so every
   pipeline parses the same way.
   ===================================================================================================== */
CREATE OR REPLACE FILE FORMAT FINCORE_RAW.LANDING.FF_CSV_GZ
  TYPE = CSV
  COMPRESSION = GZIP
  SKIP_HEADER = 1
  FIELD_DELIMITER = ','
  FIELD_OPTIONALLY_ENCLOSED_BY = '"'
  NULL_IF = ('', 'NULL')
  EMPTY_FIELD_AS_NULL = TRUE
  COMMENT = 'Standard CSV: gzip, one header row';

CREATE OR REPLACE FILE FORMAT FINCORE_RAW.LANDING.FF_JSON
  TYPE = JSON
  COMPRESSION = AUTO
  STRIP_OUTER_ARRAY = TRUE     -- harmless for NDJSON, needed if a source sends one big [ ... ] array
  COMMENT = 'Standard JSON / NDJSON';

CREATE OR REPLACE FILE FORMAT FINCORE_RAW.LANDING.FF_PARQUET
  TYPE = PARQUET
  COMMENT = 'Standard Parquet';

-- What arrived?
LIST @FINCORE_RAW.LANDING.SOURCE_DROP;

-- Query files in the stage before loading: positional columns $1, $2 ... plus metadata
SELECT METADATA$FILENAME, METADATA$FILE_ROW_NUMBER, $1, $2, $3, $6
FROM @FINCORE_RAW.LANDING.SOURCE_DROP/crm/customers/ (FILE_FORMAT => 'FINCORE_RAW.LANDING.FF_CSV_GZ')
LIMIT 10;

SELECT $1 FROM @FINCORE_RAW.LANDING.SOURCE_DROP/core_banking/accounts/ (FILE_FORMAT => 'FINCORE_RAW.LANDING.FF_JSON') LIMIT 5;
SELECT $1 FROM @FINCORE_RAW.LANDING.SOURCE_DROP/core_banking/loans/    (FILE_FORMAT => 'FINCORE_RAW.LANDING.FF_PARQUET') LIMIT 5;


/* =====================================================================================================
   SECTION 2: Customers (CSV): validate, load, capture rejects, no double loads
   ===================================================================================================== */
CREATE OR REPLACE TABLE FINCORE_RAW.CRM.CUSTOMERS (
  CUSTOMER_ID   NUMBER(38,0),
  FIRST_NAME    STRING,
  LAST_NAME     STRING,
  EMAIL         STRING,
  PHONE         STRING,
  DATE_OF_BIRTH DATE,
  NATIONAL_ID   STRING,
  CITY          STRING,
  REGION        STRING,
  SEGMENT       STRING,
  KYC_STATUS    STRING,
  CREATED_AT    TIMESTAMP_NTZ,
  UPDATED_AT    TIMESTAMP_NTZ
);

-- 2a. Dry run: report errors, load nothing
COPY INTO FINCORE_RAW.CRM.CUSTOMERS
FROM @FINCORE_RAW.LANDING.SOURCE_DROP/crm/customers/2026-12-24/
FILE_FORMAT = (FORMAT_NAME = 'FINCORE_RAW.LANDING.FF_CSV_GZ')
VALIDATION_MODE = RETURN_ERRORS;
-- Expect 3 errors: a non-numeric id, an invalid date and a column-count mismatch.

-- 2b. Real load: skip bad rows, keep going
COPY INTO FINCORE_RAW.CRM.CUSTOMERS
FROM @FINCORE_RAW.LANDING.SOURCE_DROP/crm/customers/2026-12-24/
FILE_FORMAT = (FORMAT_NAME = 'FINCORE_RAW.LANDING.FF_CSV_GZ')
ON_ERROR = CONTINUE;
-- Read the output: rows_parsed vs rows_loaded per file, errors_seen, first_error.

-- 2c. Keep the rejected rows for the source team. VALIDATE reads the errors of a past COPY job.
CREATE TABLE IF NOT EXISTS FINCORE_RAW.LANDING.LOAD_REJECTS (
  CAPTURED_AT     TIMESTAMP_LTZ,
  TARGET_TABLE    STRING,
  ERROR           STRING,
  FILE            STRING,
  LINE            NUMBER,
  COLUMN_NAME     STRING,
  REJECTED_RECORD STRING
);

INSERT INTO FINCORE_RAW.LANDING.LOAD_REJECTS
SELECT CURRENT_TIMESTAMP(), 'FINCORE_RAW.CRM.CUSTOMERS', ERROR, FILE, LINE, COLUMN_NAME, REJECTED_RECORD
FROM TABLE(VALIDATE(FINCORE_RAW.CRM.CUSTOMERS, JOB_ID => '_last'));

SELECT * FROM FINCORE_RAW.LANDING.LOAD_REJECTS;

-- 2d. Run the exact same COPY again. What happens, and why?
COPY INTO FINCORE_RAW.CRM.CUSTOMERS
FROM @FINCORE_RAW.LANDING.SOURCE_DROP/crm/customers/2026-12-24/
FILE_FORMAT = (FORMAT_NAME = 'FINCORE_RAW.LANDING.FF_CSV_GZ')
ON_ERROR = CONTINUE;

SELECT COUNT(*) FROM FINCORE_RAW.CRM.CUSTOMERS;   -- still 1,000,000


/* =====================================================================================================
   SECTION 3: Accounts (JSON): land as VARIANT with lineage
   -----------------------------------------------------------------------------------------------------
   NOTE: Landing JSON as VARIANT means a new field in the source never breaks the load. You give it a
   shape later (F07, and in the CORE layer).
   ===================================================================================================== */
CREATE OR REPLACE TABLE FINCORE_RAW.CORE_BANKING.ACCOUNTS (
  V            VARIANT,
  _SOURCE_FILE STRING,
  _SOURCE_ROW  NUMBER,
  _LOADED_AT   TIMESTAMP_LTZ
);

-- YOUR TURN 1: load the accounts files into this table with a transforming COPY:
--   COPY INTO <table> FROM (SELECT $1, METADATA$FILENAME, METADATA$FILE_ROW_NUMBER, CURRENT_TIMESTAMP() FROM @stage/path/)
--   Then: how many rows, and what is the average BALANCE? (V:BALANCE::NUMBER(18,2))



/* =====================================================================================================
   SECTION 4: Loans (Parquet): let the file define the table
   ===================================================================================================== */
-- What does Snowflake think the schema is?
SELECT *
FROM TABLE(INFER_SCHEMA(
  LOCATION    => '@FINCORE_RAW.LANDING.SOURCE_DROP/core_banking/loans/',
  FILE_FORMAT => 'FINCORE_RAW.LANDING.FF_PARQUET'));

-- YOUR TURN 2:
--   (a) CREATE TABLE FINCORE_RAW.CORE_BANKING.LOANS USING TEMPLATE (...) from that INFER_SCHEMA output
--       (hint: ARRAY_AGG(OBJECT_CONSTRUCT(*)) WITHIN GROUP (ORDER BY ORDER_ID))
--   (b) COPY the files in with MATCH_BY_COLUMN_NAME = CASE_INSENSITIVE
--   (c) DESCRIBE the table: are the types what you'd have written yourself?



/* =====================================================================================================
   SECTION 5: Monitoring loads
   ===================================================================================================== */
-- YOUR TURN 3: using the COPY_HISTORY table function (FINCORE_RAW.INFORMATION_SCHEMA.COPY_HISTORY), list for
--   CRM.CUSTOMERS in the last 2 hours: file name, status, rows parsed, rows loaded, error count, first error message.



-- Next: 02_break_fix.sql
