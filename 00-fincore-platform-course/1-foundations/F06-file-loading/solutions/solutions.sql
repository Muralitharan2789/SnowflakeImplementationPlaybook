/* F06 solutions: try first, then compare. */
USE ROLE SYSADMIN;
USE WAREHOUSE FC_LOAD_WH;

-- ===== YOUR TURN 1 =====
COPY INTO FINCORE_RAW.CORE_BANKING.ACCOUNTS (V, _SOURCE_FILE, _SOURCE_ROW, _LOADED_AT)
FROM (
  SELECT $1, METADATA$FILENAME, METADATA$FILE_ROW_NUMBER, CURRENT_TIMESTAMP()
  FROM @FINCORE_RAW.LANDING.SOURCE_DROP/core_banking/accounts/
)
FILE_FORMAT = (FORMAT_NAME = 'FINCORE_RAW.LANDING.FF_JSON')
ON_ERROR = ABORT_STATEMENT;          -- JSON as VARIANT rarely has row errors; if it does, stop and look

SELECT COUNT(*), AVG(V:BALANCE::NUMBER(18,2)) FROM FINCORE_RAW.CORE_BANKING.ACCOUNTS;

-- ===== YOUR TURN 2 =====
CREATE OR REPLACE TABLE FINCORE_RAW.CORE_BANKING.LOANS
USING TEMPLATE (
  SELECT ARRAY_AGG(OBJECT_CONSTRUCT(*)) WITHIN GROUP (ORDER BY ORDER_ID)
  FROM TABLE(INFER_SCHEMA(
    LOCATION    => '@FINCORE_RAW.LANDING.SOURCE_DROP/core_banking/loans/',
    FILE_FORMAT => 'FINCORE_RAW.LANDING.FF_PARQUET'))
);

COPY INTO FINCORE_RAW.CORE_BANKING.LOANS
FROM @FINCORE_RAW.LANDING.SOURCE_DROP/core_banking/loans/
FILE_FORMAT = (FORMAT_NAME = 'FINCORE_RAW.LANDING.FF_PARQUET')
MATCH_BY_COLUMN_NAME = CASE_INSENSITIVE;

DESCRIBE TABLE FINCORE_RAW.CORE_BANKING.LOANS;
-- Usually close to the source types. Check dates (DATE vs NUMBER/TIMESTAMP) and decimals; Parquet logical
-- types decide what you get. In production, review the inferred DDL and commit it to Git (P10). Don't infer every night.

-- ===== YOUR TURN 3 =====
SELECT FILE_NAME, STATUS, ROW_PARSED, ROW_COUNT AS ROWS_LOADED, ERROR_COUNT, FIRST_ERROR_MESSAGE, LAST_LOAD_TIME
FROM TABLE(FINCORE_RAW.INFORMATION_SCHEMA.COPY_HISTORY(
  TABLE_NAME => 'FINCORE_RAW.CRM.CUSTOMERS',
  START_TIME => DATEADD(hour, -2, CURRENT_TIMESTAMP())))
ORDER BY LAST_LOAD_TIME DESC;

-- ===== Break/fix 1: investigate =====
SELECT FILE_NAME, STATUS, ROW_PARSED, ROW_COUNT AS ROWS_LOADED, ERROR_COUNT, FIRST_ERROR_MESSAGE
FROM TABLE(FINCORE_RAW.INFORMATION_SCHEMA.COPY_HISTORY(
  TABLE_NAME => 'FINCORE_RAW.CRM.CUSTOMERS', START_TIME => DATEADD(hour, -1, CURRENT_TIMESTAMP())))
WHERE FILE_NAME ILIKE '%2026-12-25%';
-- Every row failed with a column-count mismatch (14 fields in the file, 13 columns in the table). With
-- ON_ERROR = CONTINUE the job "succeeded" and loaded 0 of 1,000 rows. Nobody was told.
SELECT COUNT(*) FROM FINCORE_RAW.CRM.CUSTOMERS WHERE CUSTOMER_ID > 2000000;   -- 0

-- ===== Break/fix 2: load properly (option a, works everywhere) =====
ALTER TABLE FINCORE_RAW.CRM.CUSTOMERS ADD COLUMN PREFERRED_LANGUAGE STRING;   -- existing rows get NULL
-- 0 rows from that file are in the table (checked above), so FORCE is safe here. Limit it to that path.
COPY INTO FINCORE_RAW.CRM.CUSTOMERS
FROM @FINCORE_RAW.LANDING.SOURCE_DROP/crm/customers/2026-12-25/
FILE_FORMAT = (FORMAT_NAME = 'FINCORE_RAW.LANDING.FF_CSV_GZ')
ON_ERROR = CONTINUE
FORCE = TRUE;

SELECT PREFERRED_LANGUAGE, COUNT(*) FROM FINCORE_RAW.CRM.CUSTOMERS GROUP BY 1;   -- NULL: 1,000,000; languages: 1,000

/* ===== Break/fix 2: option b, schema evolution (-- VERIFY options against current docs) =====
   ALTER TABLE FINCORE_RAW.CRM.CUSTOMERS SET ENABLE_SCHEMA_EVOLUTION = TRUE;
   CREATE OR REPLACE FILE FORMAT FINCORE_RAW.LANDING.FF_CSV_GZ_BYNAME
     TYPE = CSV COMPRESSION = GZIP PARSE_HEADER = TRUE FIELD_OPTIONALLY_ENCLOSED_BY = '"'
     NULL_IF = ('', 'NULL') ERROR_ON_COLUMN_COUNT_MISMATCH = FALSE;
   COPY INTO FINCORE_RAW.CRM.CUSTOMERS
   FROM @FINCORE_RAW.LANDING.SOURCE_DROP/crm/customers/2026-12-25/
   FILE_FORMAT = (FORMAT_NAME = 'FINCORE_RAW.LANDING.FF_CSV_GZ_BYNAME')
   MATCH_BY_COLUMN_NAME = CASE_INSENSITIVE ON_ERROR = CONTINUE FORCE = TRUE;
   Columns are matched by header NAME, so new columns are added automatically and order changes don't
   shift data. The catch: the source team can now change your RAW schema. Some banks want that to need an approval.
*/

-- ===== Break/fix 3: a guardrail that fails loudly =====
-- Run this right after every COPY in the job. It raises an error, which fails the task or orchestrator
-- step (P02), which alerts (data quality lesson, 01-metadata-driven-data-quality).
EXECUTE IMMEDIATE $$
DECLARE
  bad_files INTEGER;
  partial_load EXCEPTION (-20001, 'Customer load lost rows: some files loaded fewer rows than they parsed. See COPY_HISTORY / LOAD_REJECTS.');
BEGIN
  SELECT COUNT(*) INTO :bad_files
  FROM TABLE(FINCORE_RAW.INFORMATION_SCHEMA.COPY_HISTORY(
    TABLE_NAME => 'FINCORE_RAW.CRM.CUSTOMERS', START_TIME => DATEADD(hour, -1, CURRENT_TIMESTAMP())))
  WHERE ROW_COUNT < ROW_PARSED
    AND ERROR_COUNT > 3;          -- tolerance: a few bad rows are normal; a whole file is not. Agree the number with the business.
  IF (bad_files > 0) THEN
    RAISE partial_load;
  END IF;
  RETURN 'Load check passed';
END;
$$;

/* Option (a) with ERROR_ON_COLUMN_COUNT_MISMATCH = FALSE: a row with an extra comma loads with every field after
   the comma shifted one column right, and the last field dropped. It's rejected only if a shifted value fails
   a type conversion (here the phone number lands in DATE_OF_BIRTH, so it fails). If the shift only moves
   strings into string columns, it loads silently with wrong data. Matching by header name (option b), or
   quoting fields at the source, is safer. */

/* ===== Skip Test answers =====
Q1. COPY INTO ... VALIDATION_MODE = RETURN_ERRORS   (section 2a)
Q2. COPY ... ON_ERROR = CONTINUE; then INSERT ... SELECT ... FROM TABLE(VALIDATE(<table>, JOB_ID => '_last'))
Q3. CREATE TABLE ... USING TEMPLATE (SELECT ARRAY_AGG(OBJECT_CONSTRUCT(*)) ... FROM TABLE(INFER_SCHEMA(...)));
    COPY ... MATCH_BY_COLUMN_NAME = CASE_INSENSITIVE
Q4. COPY INTO t (V, F, R) FROM (SELECT $1, METADATA$FILENAME, METADATA$FILE_ROW_NUMBER FROM @stage/path/) ...
*/
