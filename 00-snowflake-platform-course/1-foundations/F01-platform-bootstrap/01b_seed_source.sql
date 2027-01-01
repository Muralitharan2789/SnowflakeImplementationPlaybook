/* =====================================================================================================
   F01 · 01b_seed_source.sql : seed FinCore's simulated source systems
   -----------------------------------------------------------------------------------------------------
   FINCORE_SRC stands in for the bank's operational systems. In real life you would never query them
   directly: later lessons "extract" files from here and load them into FINCORE_RAW.

   Creates (in FINCORE_SRC.CORE_BANKING):
     BRANCHES      200 rows
     CUSTOMERS     1,000,000 rows  (contains PII on purpose: used in P07 masking)
     ACCOUNTS      1,500,000 rows
     LOANS         300,000 rows
     TRANSACTIONS  100,000,000 rows, dates 2024-01-01 to 2026-12-31, in RANDOM order (on purpose: F03)

   Runtime: 3-8 minutes. Cost: about 0.3-0.6 credits (temporary MEDIUM warehouse, dropped at the end).
   Safe to re-run: every table is CREATE OR REPLACE.
   ===================================================================================================== */

USE ROLE SYSADMIN;

CREATE WAREHOUSE IF NOT EXISTS FC_SEED_WH
  WAREHOUSE_SIZE = 'MEDIUM' AUTO_SUSPEND = 60 AUTO_RESUME = TRUE INITIALLY_SUSPENDED = TRUE
  COMMENT = 'Temporary: F01 data seed. Dropped at end of 01b_seed_source.sql';
USE WAREHOUSE FC_SEED_WH;

CREATE DATABASE IF NOT EXISTS FINCORE_SRC COMMENT = 'Simulated FinCore source systems (lab only)';
CREATE SCHEMA   IF NOT EXISTS FINCORE_SRC.CORE_BANKING;
-- OWNERSHIP PRE-CHECK: both must show owner = SYSADMIN. If they show ACCOUNTADMIN (an earlier run used the
-- wrong role), CREATE TABLE below fails with "Insufficient privileges". Repair once, then continue:
--   USE ROLE ACCOUNTADMIN;
--   GRANT OWNERSHIP ON DATABASE FINCORE_SRC TO ROLE SYSADMIN COPY CURRENT GRANTS;
--   GRANT OWNERSHIP ON ALL SCHEMAS IN DATABASE FINCORE_SRC TO ROLE SYSADMIN COPY CURRENT GRANTS;
--   USE ROLE SYSADMIN;
SHOW DATABASES LIKE 'FINCORE_SRC';
SHOW SCHEMAS LIKE 'CORE_BANKING' IN DATABASE FINCORE_SRC;

-- Context is a convenience only: every statement below uses fully qualified names.
USE DATABASE FINCORE_SRC;
USE SCHEMA FINCORE_SRC.CORE_BANKING;

-- ---------------------------------------------------------------------------------------------------
-- BRANCHES: 20 cities, 4 per region. Branch n sits in city MOD(n,20).
-- ---------------------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE FINCORE_SRC.CORE_BANKING.BRANCHES AS
WITH g AS (
  SELECT ROW_NUMBER() OVER (ORDER BY SEQ4()) AS ID,
         UNIFORM(0, 3650, RANDOM())          AS R_DAYS
  FROM TABLE(GENERATOR(ROWCOUNT => 200))
)
SELECT
  ID                                                                     AS BRANCH_ID,
  'FinCore ' || ARRAY_CONSTRUCT('Delhi','Chandigarh','Jaipur','Lucknow',
                                'Chennai','Bengaluru','Hyderabad','Kochi',
                                'Kolkata','Bhubaneswar','Patna','Guwahati',
                                'Mumbai','Pune','Ahmedabad','Surat',
                                'Nagpur','Bhopal','Indore','Raipur')[MOD(ID, 20)]::STRING
               || ' #' || LPAD(ID::STRING, 3, '0')                       AS BRANCH_NAME,
  ARRAY_CONSTRUCT('Delhi','Chandigarh','Jaipur','Lucknow',
                  'Chennai','Bengaluru','Hyderabad','Kochi',
                  'Kolkata','Bhubaneswar','Patna','Guwahati',
                  'Mumbai','Pune','Ahmedabad','Surat',
                  'Nagpur','Bhopal','Indore','Raipur')[MOD(ID, 20)]::STRING AS CITY,
  ARRAY_CONSTRUCT('NORTH','SOUTH','EAST','WEST','CENTRAL')[FLOOR(MOD(ID, 20) / 4)::INT]::STRING AS REGION,
  DATEADD(day, -R_DAYS, '2024-01-01'::DATE)                              AS OPENED_DATE
FROM g;

-- ---------------------------------------------------------------------------------------------------
-- CUSTOMERS: random values are drawn in the CTE, then shaped in the outer SELECT
-- (so one random draw drives each derived column consistently).
-- ---------------------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE FINCORE_SRC.CORE_BANKING.CUSTOMERS AS
WITH g AS (
  SELECT ROW_NUMBER() OVER (ORDER BY SEQ4()) AS ID,
         UNIFORM(0, 19, RANDOM())            AS R_FIRST,
         UNIFORM(0, 19, RANDOM())            AS R_LAST,
         UNIFORM(0, 19, RANDOM())            AS R_CITY,
         UNIFORM(1, 100, RANDOM())           AS R_SEG,
         UNIFORM(1, 100, RANDOM())           AS R_KYC,
         UNIFORM(18*365, 80*365, RANDOM())   AS R_AGE_DAYS,
         UNIFORM(0, 1095, RANDOM())          AS R_CREATED_DAYS,
         UNIFORM(6000000000, 9999999999, RANDOM()) AS R_PHONE,
         UNIFORM(0, 99999999, RANDOM())      AS R_NID
  FROM TABLE(GENERATOR(ROWCOUNT => 1000000))
), shaped AS (
  SELECT
    ID AS CUSTOMER_ID,
    ARRAY_CONSTRUCT('Aarav','Vivaan','Aditya','Diya','Ananya','Ishaan','Kavya','Arjun','Meera','Rohan',
                    'Priya','Karthik','Lakshmi','Rahul','Sneha','Vikram','Neha','Suresh','Divya','Farhan')[R_FIRST]::STRING AS FIRST_NAME,
    ARRAY_CONSTRUCT('Sharma','Iyer','Reddy','Patel','Nair','Gupta','Khan','Das','Menon','Singh',
                    'Rao','Bose','Joshi','Pillai','Mehta','Kumar','Chatterjee','Verma','Naidu','Shah')[R_LAST]::STRING   AS LAST_NAME,
    R_CITY, R_SEG, R_KYC, R_AGE_DAYS, R_CREATED_DAYS, R_PHONE, R_NID
  FROM g
)
SELECT
  CUSTOMER_ID,
  FIRST_NAME,
  LAST_NAME,
  LOWER(FIRST_NAME || '.' || LAST_NAME || CUSTOMER_ID::STRING || '@example.com')       AS EMAIL,
  '+91' || R_PHONE::STRING                                                             AS PHONE,
  DATEADD(day, -R_AGE_DAYS, '2026-01-01'::DATE)                                        AS DATE_OF_BIRTH,
  'NID' || LPAD(R_NID::STRING, 8, '0')                                                 AS NATIONAL_ID,
  ARRAY_CONSTRUCT('Delhi','Chandigarh','Jaipur','Lucknow','Chennai','Bengaluru','Hyderabad','Kochi',
                  'Kolkata','Bhubaneswar','Patna','Guwahati','Mumbai','Pune','Ahmedabad','Surat',
                  'Nagpur','Bhopal','Indore','Raipur')[R_CITY]::STRING                  AS CITY,
  ARRAY_CONSTRUCT('NORTH','SOUTH','EAST','WEST','CENTRAL')[FLOOR(R_CITY / 4)::INT]::STRING   AS REGION,
  CASE WHEN R_SEG <= 70 THEN 'RETAIL' WHEN R_SEG <= 85 THEN 'PREMIER'
       WHEN R_SEG <= 90 THEN 'PRIVATE' ELSE 'SME' END                                  AS SEGMENT,
  CASE WHEN R_KYC <= 92 THEN 'VERIFIED' WHEN R_KYC <= 98 THEN 'PENDING' ELSE 'REJECTED' END AS KYC_STATUS,
  DATEADD(day, R_CREATED_DAYS, '2024-01-01'::TIMESTAMP_NTZ)                            AS CREATED_AT,
  DATEADD(day, R_CREATED_DAYS, '2024-01-01'::TIMESTAMP_NTZ)                            AS UPDATED_AT
FROM shaped;

-- ---------------------------------------------------------------------------------------------------
-- ACCOUNTS
-- ---------------------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE FINCORE_SRC.CORE_BANKING.ACCOUNTS AS
WITH g AS (
  SELECT ROW_NUMBER() OVER (ORDER BY SEQ4()) AS ID,
         UNIFORM(1, 1000000, RANDOM())       AS R_CUST,
         UNIFORM(1, 200, RANDOM())           AS R_BRANCH,
         UNIFORM(1, 100, RANDOM())           AS R_TYPE,
         UNIFORM(1, 100, RANDOM())           AS R_STATUS,
         UNIFORM(0, 1095, RANDOM())          AS R_OPEN_DAYS,
         UNIFORM(0::FLOAT, 2000000::FLOAT, RANDOM()) AS R_BAL
  FROM TABLE(GENERATOR(ROWCOUNT => 1500000))
)
SELECT
  ID                                                         AS ACCOUNT_ID,
  R_CUST                                                     AS CUSTOMER_ID,
  R_BRANCH                                                   AS BRANCH_ID,
  CASE WHEN R_TYPE <= 60 THEN 'SAVINGS' WHEN R_TYPE <= 90 THEN 'CURRENT' ELSE 'FIXED_DEPOSIT' END AS ACCOUNT_TYPE,
  'INR'                                                      AS CURRENCY,
  DATEADD(day, R_OPEN_DAYS, '2024-01-01'::DATE)              AS OPENED_DATE,
  CASE WHEN R_STATUS <= 90 THEN 'ACTIVE' WHEN R_STATUS <= 97 THEN 'DORMANT' ELSE 'CLOSED' END AS STATUS,
  ROUND(R_BAL, 2)::NUMBER(18,2)                              AS BALANCE
FROM g;

-- ---------------------------------------------------------------------------------------------------
-- LOANS
-- ---------------------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE FINCORE_SRC.CORE_BANKING.LOANS AS
WITH g AS (
  SELECT ROW_NUMBER() OVER (ORDER BY SEQ4()) AS ID,
         UNIFORM(1, 1000000, RANDOM())       AS R_CUST,
         UNIFORM(1, 200, RANDOM())           AS R_BRANCH,
         UNIFORM(0, 4, RANDOM())             AS R_PROD,
         UNIFORM(1, 100, RANDOM())           AS R_STATUS,
         UNIFORM(0, 1095, RANDOM())          AS R_START_DAYS,
         UNIFORM(50000::FLOAT, 15000000::FLOAT, RANDOM()) AS R_PRINCIPAL,
         UNIFORM(750, 1800, RANDOM())        AS R_RATE_BPS,
         UNIFORM(0, 5, RANDOM())             AS R_TERM
  FROM TABLE(GENERATOR(ROWCOUNT => 300000))
)
SELECT
  ID                                                                          AS LOAN_ID,
  R_CUST                                                                      AS CUSTOMER_ID,
  R_BRANCH                                                                    AS BRANCH_ID,
  ARRAY_CONSTRUCT('HOME','AUTO','PERSONAL','EDUCATION','SME')[R_PROD]::STRING AS PRODUCT,
  ROUND(R_PRINCIPAL, 2)::NUMBER(18,2)                                         AS PRINCIPAL,
  (R_RATE_BPS / 100)::NUMBER(5,2)                                             AS INTEREST_RATE,
  ARRAY_CONSTRUCT(12, 24, 36, 60, 120, 240)[R_TERM]::INT                      AS TERM_MONTHS,
  DATEADD(day, R_START_DAYS, '2024-01-01'::DATE)                              AS START_DATE,
  CASE WHEN R_STATUS <= 75 THEN 'ACTIVE' WHEN R_STATUS <= 90 THEN 'CLOSED'
       WHEN R_STATUS <= 96 THEN 'DELINQUENT' ELSE 'DEFAULT' END              AS STATUS
FROM g;

-- ---------------------------------------------------------------------------------------------------
-- TRANSACTIONS: 100M rows. No ROW_NUMBER here (it would force a 100M-row sort); SEQ8() gives unique ids.
-- 94,608,000 seconds = 3 years from 2024-01-01.
-- ---------------------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE FINCORE_SRC.CORE_BANKING.TRANSACTIONS AS
WITH g AS (
  SELECT SEQ8()                                                                  AS TXN_ID,
         UNIFORM(1, 1500000, RANDOM())                                           AS ACCOUNT_ID,
         DATEADD(second, UNIFORM(0, 94608000, RANDOM()), '2024-01-01 00:00:00'::TIMESTAMP_NTZ) AS TXN_TS,
         UNIFORM(1, 100, RANDOM())                                               AS R_TYPE,
         UNIFORM(0, 4, RANDOM())                                                 AS R_CH,
         UNIFORM(0, 9, RANDOM())                                                 AS R_MCC,
         UNIFORM(10::FLOAT, 50000::FLOAT, RANDOM())                              AS R_AMT
  FROM TABLE(GENERATOR(ROWCOUNT => 100000000))
)
SELECT
  TXN_ID,
  ACCOUNT_ID,
  TXN_TS,
  TXN_TS::DATE                                                                   AS TXN_DATE,
  IFF(R_TYPE <= 60, 'DEBIT', 'CREDIT')                                           AS TXN_TYPE,
  ARRAY_CONSTRUCT('ATM','POS','ONLINE','BRANCH','UPI')[R_CH]::STRING             AS CHANNEL,
  ROUND(R_AMT, 2)::NUMBER(18,2)                                                  AS AMOUNT,
  'INR'                                                                          AS CURRENCY,
  ARRAY_CONSTRUCT('GROCERY','FUEL','TRAVEL','DINING','UTILITIES','ELECTRONICS',
                  'HEALTH','EDUCATION','ENTERTAINMENT','TRANSFER')[R_MCC]::STRING AS MERCHANT_CATEGORY
FROM g;

-- Quick check
SELECT 'BRANCHES' AS T, COUNT(*) AS N FROM FINCORE_SRC.CORE_BANKING.BRANCHES UNION ALL
SELECT 'CUSTOMERS', COUNT(*) FROM FINCORE_SRC.CORE_BANKING.CUSTOMERS          UNION ALL
SELECT 'ACCOUNTS', COUNT(*) FROM FINCORE_SRC.CORE_BANKING.ACCOUNTS            UNION ALL
SELECT 'LOANS', COUNT(*) FROM FINCORE_SRC.CORE_BANKING.LOANS                  UNION ALL
SELECT 'TRANSACTIONS', COUNT(*) FROM FINCORE_SRC.CORE_BANKING.TRANSACTIONS;

-- Drop the temporary seed warehouse (it auto-suspends anyway, but leaving it around invites misuse)
USE WAREHOUSE FC_ADMIN_WH;     -- created in 01_lab.sql section 1 / 90_fast_forward.sql
DROP WAREHOUSE IF EXISTS FC_SEED_WH;
