/* =====================================================================================================
   F06 · 02_break_fix.sql : "The CRM team added a column and didn't tell anyone"
   -----------------------------------------------------------------------------------------------------
   The setup drops tonight's customer file (1,000 new customers). The CRM team added PREFERRED_LANGUAGE
   as a new last column. Then the nightly job runs exactly as it did yesterday.

   CHALLENGE (35 min):
     1. Run the setup and the nightly job. Then work out from the load evidence (not from this comment)
        what happened to tonight's 1,000 customers.
     2. Load them with the new column kept (FINCORE_RAW.CRM.CUSTOMERS gets a PREFERRED_LANGUAGE column).
        Yesterday's 1,000,000 rows must stay as they are (PREFERRED_LANGUAGE NULL).
     3. Make sure the job won't silently drop rows like this again. Write your design choice in the lesson worksheet:
          a) ALTER TABLE ADD COLUMN by hand + ERROR_ON_COLUMN_COUNT_MISMATCH = FALSE
          b) schema evolution (ENABLE_SCHEMA_EVOLUTION + MATCH_BY_COLUMN_NAME + PARSE_HEADER)
          c) something else
        With ERROR_ON_COLUMN_COUNT_MISMATCH = FALSE, what happens to a row like yesterday's "Smith,Jr"?
        Is it always rejected, or only when a shifted value happens to fail a type conversion?
   ===================================================================================================== */
USE ROLE SYSADMIN;
USE WAREHOUSE FC_LOAD_WH;

-- ------------------------------ setup: tonight's file arrives ------------------------------
REMOVE @FINCORE_RAW.LANDING.SOURCE_DROP/crm/customers/2026-12-25/;
COPY INTO @FINCORE_RAW.LANDING.SOURCE_DROP/crm/customers/2026-12-25/customers_
FROM (
  SELECT (2000000 + N)::STRING AS CUSTOMER_ID,
         'New' AS FIRST_NAME, 'Customer' || N::STRING AS LAST_NAME,
         'new.customer' || N::STRING || '@example.com' AS EMAIL,
         '+919100000000' AS PHONE, '1995-05-05' AS DATE_OF_BIRTH, 'NID90000000' AS NATIONAL_ID,
         'Chennai' AS CITY, 'SOUTH' AS REGION, 'RETAIL' AS SEGMENT, 'PENDING' AS KYC_STATUS,
         '2026-12-25 09:00:00' AS CREATED_AT, '2026-12-25 09:00:00' AS UPDATED_AT,
         ARRAY_CONSTRUCT('ta','hi','en','te','kn')[R_LANG]::STRING AS PREFERRED_LANGUAGE
  FROM (SELECT ROW_NUMBER() OVER (ORDER BY SEQ4()) AS N, UNIFORM(0, 4, RANDOM()) AS R_LANG
        FROM TABLE(GENERATOR(ROWCOUNT => 1000)))
)
FILE_FORMAT = (TYPE = CSV COMPRESSION = GZIP FIELD_OPTIONALLY_ENCLOSED_BY = NONE)
HEADER = TRUE SINGLE = FALSE;

-- ------------------------------ the nightly job, unchanged since yesterday ------------------------------
COPY INTO FINCORE_RAW.CRM.CUSTOMERS
FROM @FINCORE_RAW.LANDING.SOURCE_DROP/crm/customers/
FILE_FORMAT = (FORMAT_NAME = 'FINCORE_RAW.LANDING.FF_CSV_GZ')
ON_ERROR = CONTINUE;
-- ---------------------------------------------------------------------------------------------------------

-- 1. Investigate here (COPY_HISTORY, VALIDATE, row counts)



-- 2. Load them properly here



-- 3. Your guardrail here (e.g. a check that fails loudly when a file loads less than it parsed)
