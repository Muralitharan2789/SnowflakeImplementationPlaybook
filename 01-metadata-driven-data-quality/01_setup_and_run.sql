/* =====================================================================================
   METADATA-DRIVEN DATA QUALITY IN SNOWFLAKE
   Rules are rows in a control table. Two procedures attach them to tables and run them.

   WHAT YOU WILL SEE
     - ~9.5 million rows in a sales star schema (TPC-H SF1): 2 facts, 5 dimensions, 1 staging feed.
     - 19 data quality rules across 7 dimensions, defined as ROWS in one table:
         Completeness, Uniqueness, Validity (pattern + domain + format), Integrity (fact -> dimension,
         including a compound key), Consistency, Timeliness, Volume.
     - Every rule runs INSIDE Snowflake as a Data Metric Function with a native EXPECTATION
       (pass/fail threshold). Nothing leaves the platform: no extra servers or connectors.
     - A clean baseline (100%), then a "bad load" with 16 planted defects, then proof that every
       defect was judged as expected (15 caught, 1 deliberately inside its tolerance) with zero false
       alarms, a drill-down to the exact failing rows, a new rule
       added with one INSERT, remediation, and a return to 100%.

   DEMO RUN SHEET (about 20 minutes when presented live)
     BEFORE PRESENTING   Run ACT 0 to ACT 7 (about 5 minutes on an XS warehouse). Rehearse once end to
                         end, run 99_cleanup.sql, then rebuild so the audience sees a fresh history.
     LIVE                ACT 1  "This is our warehouse": row counts.
                         ACT 5  "This is ALL our DQ configuration": SELECT * FROM DQ.DQ_RULES (19 rows).
                         ACT 6  "Snowflake itself owns these checks": reference/expectation views,
                                then open the table's Data Quality tab in Snowsight.
                         ACT 7  Baseline scorecard: 100%.
                         ACT 8  "A bad load just arrived": run the injection block.
                         ACT 9  Re-run: scorecard drops, alerts carry business impact, drill into rows,
                                detection proof shows every defect caught with its exact count and the
                                controls still green (D16 waits for its rule in ACT 10).
                         ACT 10 "New requirement from the business": one INSERT, no code change.
                         ACT 11 Fix the data, re-run, back to 100%, trend shows the dip and recovery.
                         ACT 12 How this runs in production: schedule, email alerts, anomaly detection,
                                cost visibility, Snowsight dashboard.

   REQUIREMENTS
     - Enterprise edition or higher (DMFs, expectations, REFERENTIAL_INTEGRITY_COUNT).
     - SNOWFLAKE_SAMPLE_DATA share (TPCH_SF1).
     - A role that can create a database, plus the grants in ACT 0.
   The defect counts below are calibrated for TPCH_SF1. If you switch to TPCH_SF10, the checks still
   work, but the expected numbers in the defect ledger (ACT 8) will no longer match.

   HOW TO READ THIS FILE
     Run it top to bottom, one ACT at a time (in Snowsight, select an ACT and press Run, or run
     statement by statement). Every ACT starts with a box that says WHY it exists, WHAT it does and
     WHAT YOU SHOULD SEE. Lines starting with "-- SHOW ON SCREEN" are the key queries to present.
     Expected results are written next to each CALL so you can tell at a glance if something is off.

   THE BIG PICTURE (how the pieces talk to each other)

       DQ.DQ_RULES  (one row per rule: what to check, where, and the pass threshold)
            |
            | CALL DQ.SYNC_DQ_RULES()           reads new / switched-off rows and runs the ALTER TABLE
            v                                   statements for you (attach or detach)
       Snowflake tables in SALES  <-- each table now carries its DMFs + EXPECTATIONS + a schedule
            |                         (this is Snowflake's own metadata, visible in Snowsight)
            |
            +--> Snowflake's scheduler runs the checks automatically (serverless, on the table's schedule)
            |
            +--> CALL DQ.RUN_DQ_CHECKS()        asks Snowflake to evaluate every expectation NOW and
                         |                      stores the answers
                         v
       DQ.DQ_RESULTS (every measurement)  DQ.DQ_ALERTS (only failures)  DQ.DQ_RUN_LOG (one row per run)
                         |
                         v
       Views: VW_DQ_LATEST, VW_DQ_SCORECARD, VW_DQ_BY_DIMENSION, VW_DQ_TREND, VW_DQ_OPEN_ALERTS,
              VW_DQ_DETECTION_PROOF          and   CALL DQ.DQ_FAILED_ROWS('<rule>') for the bad rows

   GLOSSARY
     DMF (data metric function)  A function that looks at a table (or some of its columns) and returns
                                 ONE number, e.g. "how many NULLs". Snowflake ships a library of them
                                 in SNOWFLAKE.CORE (SHOW DATA METRIC FUNCTIONS IN SCHEMA SNOWFLAKE.CORE); you can write
                                 your own with CREATE DATA METRIC FUNCTION.
     Association / attach        Linking a DMF to a table: ALTER TABLE t ADD DATA METRIC FUNCTION ...
                                 From then on Snowflake runs it on the table's schedule.
     Expectation                 The pass condition on that number, e.g. VALUE = 0 or VALUE < 1.
                                 Snowflake records "violated: true/false" every time the DMF runs.
     Schedule                    When a table's DMFs run: every N minutes, a cron, or TRIGGER_ON_CHANGES
                                 (whenever rows change). One schedule per table, shared by its DMFs.
     Metric value                The number a DMF returned (e.g. 120 orphan orders).
     Status                      Our label for one measurement: PASS (expectation met), ISSUE (violated),
                                 ERROR (could not be evaluated), NOT_RUN (never measured yet).
   ===================================================================================== */


/* =====================================================================================
   ACT 0: PREREQUISITES AND SANDBOX
   WHY      DMFs run on Snowflake's serverless compute and read from the shared SNOWFLAKE database,
            so the role needs a few privileges beyond normal table access.
   WHAT     Creates one database with two schemas:
              SALES  the data being monitored (in real life: owned by a business domain team)
              DQ     the framework (rules, results, procedures, custom DMFs). Keeping it separate
                     mirrors production, where one governance schema watches many data schemas.
   EXPECT   "Statement executed successfully" for each line. Cleanup later is one DROP DATABASE.
   ===================================================================================== */
-- OWNER ROLE: everything in this demo is created and owned by SYSADMIN. Never build it as ACCOUNTADMIN:
-- ACCOUNTADMIN-owned objects are invisible to SYSADMIN, and a later run fails with "Insufficient privileges".
-- One-time grants (run as ACCOUNTADMIN if SYSADMIN doesn't have them yet).
--   EXECUTE DATA METRIC FUNCTION   lets the role's tables run DMFs on Snowflake's serverless compute
--   SNOWFLAKE.DATA_METRIC_USER     lets the role use the system DMFs in SNOWFLAKE.CORE
--   DATA_QUALITY_MONITORING_VIEWER lets the role read Snowflake's native DQ results (ACT 12)
-- USE ROLE ACCOUNTADMIN;
-- GRANT EXECUTE DATA METRIC FUNCTION ON ACCOUNT TO ROLE SYSADMIN;                 -- run DMFs (serverless)
-- GRANT DATABASE ROLE SNOWFLAKE.DATA_METRIC_USER TO ROLE SYSADMIN;                -- use the system DMFs
-- GRANT APPLICATION ROLE SNOWFLAKE.DATA_QUALITY_MONITORING_VIEWER TO ROLE SYSADMIN; -- read native results
-- If an earlier run created DMF_DEMO_DB as ACCOUNTADMIN, repair it once:
-- GRANT OWNERSHIP ON DATABASE DMF_DEMO_DB TO ROLE SYSADMIN COPY CURRENT GRANTS;
-- GRANT OWNERSHIP ON ALL SCHEMAS IN DATABASE DMF_DEMO_DB TO ROLE SYSADMIN COPY CURRENT GRANTS;
USE ROLE SYSADMIN;

-- USE WAREHOUSE <your_warehouse>;   -- any warehouse SYSADMIN can use. XS is enough; SMALL makes ACT 1 faster

CREATE DATABASE IF NOT EXISTS DMF_DEMO_DB;
CREATE SCHEMA IF NOT EXISTS DMF_DEMO_DB.SALES;   -- the monitored data (what a business domain owns)
CREATE SCHEMA IF NOT EXISTS DMF_DEMO_DB.DQ;      -- the DQ framework: rules, results, procedures, custom DMFs
USE SCHEMA DMF_DEMO_DB.DQ;


/* =====================================================================================
   ACT 1: THE DATA (about 9.5M rows, sales star schema copied from TPC-H SF1)
   WHY      A demo on 1,000 rows looks like a toy. TPC-H is Snowflake's built-in benchmark data: a
            realistic order-to-delivery model at a size that proves the checks scale.
            We COPY it because DMFs can only be attached to tables you own (the share is read-only).
   WHAT     A classic star schema:
              FACT_ORDERS   (order headers)  -> DIM_CUSTOMER -> DIM_NATION
              FACT_LINEITEM (order lines)    -> FACT_ORDERS (header/detail)
                                             -> DIM_PART, DIM_SUPPLIER
                                             -> DIM_PARTSUPP (which supplier may sell which part:
                                                a COMPOUND key of part + supplier)
              STG_VENDOR_FEED  a small daily file landing in staging (timeliness and volume checks)
            C_EMAIL is generated (TPC-H has no emails) so we can show format validation.
            LOAD_TS records when each row was loaded, which is what freshness checks look at.
   EXPECT   Takes 1-2 minutes on XS. The final SELECT lists the row count of every table.
            Everything starts clean, so the baseline run (ACT 7) shows 100%. Defects come in ACT 8.
   NOTE     Never use CREATE OR REPLACE on these tables after ACT 6. Replacing a table silently drops
            its DMF associations. (RUN_DQ_CHECKS would then report ERROR "Expectation not found",
            which is the point: broken monitoring is visible, never silently green.)
   ===================================================================================== */
CREATE OR REPLACE TABLE DMF_DEMO_DB.SALES.DIM_NATION AS
SELECT N_NATIONKEY, N_NAME, N_REGIONKEY
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.NATION;                                   -- 25 rows

CREATE OR REPLACE TABLE DMF_DEMO_DB.SALES.DIM_CUSTOMER AS
-- C_PHONE is widened from the source's VARCHAR(15) to 20 so ACT 8 can plant '+25-989-741-2988' (16 chars).
SELECT C_CUSTKEY, C_NAME, C_ADDRESS, C_NATIONKEY, C_PHONE::VARCHAR(20) AS C_PHONE, C_ACCTBAL, C_MKTSEGMENT,
       LOWER(REPLACE(C_NAME, '#', '.')) || '@example.com' AS C_EMAIL,         -- customer.000000001@example.com
       CURRENT_TIMESTAMP()::TIMESTAMP_LTZ                 AS LOAD_TS
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.CUSTOMER;                                 -- 150,000 rows

CREATE OR REPLACE TABLE DMF_DEMO_DB.SALES.DIM_PART AS
SELECT P_PARTKEY, P_NAME, P_MFGR, P_BRAND, P_TYPE, P_RETAILPRICE
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.PART;                                     -- 200,000 rows

CREATE OR REPLACE TABLE DMF_DEMO_DB.SALES.DIM_SUPPLIER AS
SELECT S_SUPPKEY, S_NAME, S_NATIONKEY, S_PHONE
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.SUPPLIER;                                 -- 10,000 rows

-- Which supplier is contracted to supply which part (compound key PS_PARTKEY + PS_SUPPKEY).
CREATE OR REPLACE TABLE DMF_DEMO_DB.SALES.DIM_PARTSUPP AS
SELECT PS_PARTKEY, PS_SUPPKEY, PS_AVAILQTY, PS_SUPPLYCOST
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.PARTSUPP;                                 -- 800,000 rows

CREATE OR REPLACE TABLE DMF_DEMO_DB.SALES.FACT_ORDERS AS
SELECT O_ORDERKEY, O_CUSTKEY, O_ORDERSTATUS, O_TOTALPRICE, O_ORDERDATE, O_ORDERPRIORITY,
       CURRENT_TIMESTAMP()::TIMESTAMP_LTZ AS LOAD_TS
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.ORDERS;                                   -- 1,500,000 rows

CREATE OR REPLACE TABLE DMF_DEMO_DB.SALES.FACT_LINEITEM AS
SELECT L_ORDERKEY, L_LINENUMBER, L_PARTKEY, L_SUPPKEY, L_QUANTITY, L_EXTENDEDPRICE,
       L_SHIPDATE, L_RECEIPTDATE, L_SHIPMODE,
       CURRENT_TIMESTAMP()::TIMESTAMP_LTZ AS LOAD_TS
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.LINEITEM;                                 -- ~6,000,000 rows

-- A daily file from a vendor, landed in staging. Used for the timeliness and volume scenarios.
-- FEED_ID numbers the rows 1..5000 so ACT 8 can "lose" an exact number of them (keep 1..1200).
CREATE OR REPLACE TABLE DMF_DEMO_DB.SALES.STG_VENDOR_FEED AS
SELECT ROW_NUMBER() OVER (ORDER BY PS_PARTKEY, PS_SUPPKEY) AS FEED_ID,
       PS_PARTKEY, PS_SUPPKEY, PS_AVAILQTY,
       CURRENT_TIMESTAMP()::TIMESTAMP_LTZ AS LOAD_TS
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.PARTSUPP
ORDER BY PS_PARTKEY, PS_SUPPKEY
LIMIT 5000;                                                                    -- 5,000 rows

-- SHOW ON SCREEN: the size of what we're about to govern.
SELECT 'FACT_LINEITEM' AS TABLE_NAME, COUNT(*) AS ROW_COUNT FROM DMF_DEMO_DB.SALES.FACT_LINEITEM
UNION ALL SELECT 'FACT_ORDERS',     COUNT(*) FROM DMF_DEMO_DB.SALES.FACT_ORDERS
UNION ALL SELECT 'DIM_PARTSUPP',    COUNT(*) FROM DMF_DEMO_DB.SALES.DIM_PARTSUPP
UNION ALL SELECT 'DIM_PART',        COUNT(*) FROM DMF_DEMO_DB.SALES.DIM_PART
UNION ALL SELECT 'DIM_CUSTOMER',    COUNT(*) FROM DMF_DEMO_DB.SALES.DIM_CUSTOMER
UNION ALL SELECT 'DIM_SUPPLIER',    COUNT(*) FROM DMF_DEMO_DB.SALES.DIM_SUPPLIER
UNION ALL SELECT 'STG_VENDOR_FEED', COUNT(*) FROM DMF_DEMO_DB.SALES.STG_VENDOR_FEED
UNION ALL SELECT 'DIM_NATION',      COUNT(*) FROM DMF_DEMO_DB.SALES.DIM_NATION
ORDER BY ROW_COUNT DESC;


/* =====================================================================================
   ACT 2: FRAMEWORK TABLES
   WHY      The main idea: rules are DATA, not code. These tables hold the rules, the
            schedule per table, and every result, so there is one central record of what exists,
            what ran, and what failed.
   WHAT     DQ_RULES           the configuration (one row per rule)
            DQ_TABLE_SCHEDULE  when each table's checks run automatically
            DQ_RESULTS         every measurement of every run (history and audit trail)
            DQ_ALERTS          only the failures, worded for humans
            DQ_RUN_LOG         one row per run (who triggered it, totals)
            DQ_DEFECT_LEDGER   demo only: what we break on purpose in ACT 8, so we can prove detection
            DQ_RECEIPT_BEFORE_SHIP  a hand-written custom DMF
   EXPECT   All statements succeed. Tables are empty until ACT 5.
   ===================================================================================== */

/* DQ_RULES: one row = one rule. This table IS the configuration.

   LIFE OF A RULE (the two flags):
       INSERT row                    ACTIVE_FLAG='Y', APPLIED_FLAG='N'   "wanted, not attached yet"
       CALL SYNC_DQ_RULES()     ->   ACTIVE_FLAG='Y', APPLIED_FLAG='Y'   "attached, will be measured"
       UPDATE ACTIVE_FLAG='N'        ACTIVE_FLAG='N', APPLIED_FLAG='Y'   "unwanted, still attached"
       CALL SYNC_DQ_RULES()     ->   ACTIVE_FLAG='N', APPLIED_FLAG='N'   "switched off and detached"
   If an attach fails, APPLIED_FLAG stays 'N' and LAST_ERROR says why; the next SYNC retries it.

   CHECK_TYPE tells the procedures how to attach the rule:
     SYSTEM           Snowflake's own DMF: SNOWFLAKE.CORE.<DMF_NAME> ON (<COLUMN_NAMES>)
                      (NULL_COUNT, DUPLICATE_COUNT, INVALID_EMAIL_COUNT, FRESHNESS, ROW_COUNT, ...)
     CUSTOM           A DMF we wrote ourselves, in the DQ schema (see below).
     ACCEPTED_VALUES  Domain check. RULE_ARG holds the condition, e.g. COL IN ('A','B').
     PATTERN          Regex check. RULE_ARG holds the regex. The framework GENERATES a custom DMF
                      for the rule, so a new pattern needs only an INSERT. NULLs are skipped (that's
                      the job of a NULL_COUNT rule). Snowflake's REGEXP_LIKE matches the WHOLE value,
                      so no ^ or $ anchors are needed.
     REFERENTIAL      Fact -> dimension integrity with Snowflake's REFERENTIAL_INTEGRITY_COUNT.
                      REF_TABLE / REF_COLUMNS name the parent. Several columns = compound key.
                      NULL foreign keys are not counted (standard FK semantics).
   EXPECTATION is the pass condition on the metric, written with VALUE, e.g. 'VALUE = 0' or 'VALUE < 1'.
   It becomes a native Snowflake EXPECTATION named after RULE_ID, so Snowsight shows pass/fail too.

   EXAMPLE: the row  ('ORD_CUSTOMER_FK', ..., TABLE_NAME 'FACT_ORDERS', COLUMN_NAMES 'O_CUSTKEY',
                      CHECK_TYPE 'REFERENTIAL', REF_TABLE 'DIM_CUSTOMER', REF_COLUMNS 'C_CUSTKEY')
   becomes this statement when SYNC runs:
       ALTER TABLE DMF_DEMO_DB.SALES.FACT_ORDERS
         ADD DATA METRIC FUNCTION SNOWFLAKE.CORE.REFERENTIAL_INTEGRITY_COUNT
         ON (O_CUSTKEY, TABLE(DMF_DEMO_DB.SALES.DIM_CUSTOMER(C_CUSTKEY)))
         EXPECTATION ORD_CUSTOMER_FK (VALUE = 0);
   You never write that statement yourself. */
CREATE OR REPLACE TABLE DMF_DEMO_DB.DQ.DQ_RULES (
  RULE_ID          STRING NOT NULL,              -- unique and identifier-safe: also the expectation name
  RULE_NAME        STRING NOT NULL,              -- business-readable name
  DQ_DIMENSION     STRING,                       -- Completeness | Uniqueness | Validity | Integrity | Consistency | Timeliness | Volume
  SEVERITY         STRING,                       -- CRITICAL | HIGH | MEDIUM | LOW
  OWNER            STRING,                       -- data steward / team accountable for fixing it
  DATABASE_NAME    STRING DEFAULT 'DMF_DEMO_DB',
  SCHEMA_NAME      STRING DEFAULT 'SALES',
  TABLE_NAME       STRING NOT NULL,
  COLUMN_NAMES     STRING,                       -- comma-separated; '' for table-level metrics (ROW_COUNT)
  CHECK_TYPE       STRING NOT NULL,              -- SYSTEM | CUSTOM | ACCEPTED_VALUES | PATTERN | REFERENTIAL
  DMF_NAME         STRING,                       -- for SYSTEM and CUSTOM
  RULE_ARG         STRING,                       -- ACCEPTED_VALUES condition or PATTERN regex
  REF_TABLE        STRING,                       -- REFERENTIAL: parent table (TABLE, SCHEMA.TABLE or DB.SCHEMA.TABLE)
  REF_COLUMNS      STRING,                       -- REFERENTIAL: parent key column(s), same order as COLUMN_NAMES
  EXPECTATION      STRING DEFAULT 'VALUE = 0',   -- pass condition
  DRILLDOWN_FILTER STRING,                       -- optional WHERE clause listing failing rows (for CUSTOM etc.)
  BUSINESS_IMPACT  STRING,                       -- why the business should care; shown in every alert
  ACTIVE_FLAG      STRING DEFAULT 'Y',           -- 'N' = switch off: SYNC detaches it from the table
  APPLIED_FLAG     STRING DEFAULT 'N',           -- written by SYNC: is it attached in Snowflake right now?
  RESOLVED_DMF     STRING,                       -- written by SYNC: the exact DMF that was attached
  ATTACHED_AT      TIMESTAMP_LTZ,
  LAST_RUN_AT      TIMESTAMP_LTZ,
  LAST_ERROR       STRING,                       -- written by SYNC when an attach/detach fails
  CONSTRAINT PK_DQ_RULES PRIMARY KEY (RULE_ID)   -- documentation only; Snowflake does not enforce it
);

-- One schedule per table (Snowflake allows exactly one DMF schedule per table, shared by all its DMFs).
-- Tables not listed get the default from the SYNC procedure ('60 MINUTE').
-- Accepted schedule formats:
--   '<n> MINUTE'                  every n minutes (5, 15, 30, 60, 720 or 1440)
--   'USING CRON <cron> <tz>'      cron expression with a time zone, e.g. nightly at 02:00 IST
--   'TRIGGER_ON_CHANGES'          whenever rows are inserted, updated or deleted
-- Scheduled runs are separate from our RUN_DQ_CHECKS procedure: they happen automatically and
-- their results show in Snowsight's Data Quality tab. RUN_DQ_CHECKS is the "check now" button.
-- Cost note: scheduled DMFs use serverless credits until the tables are dropped, so run the cleanup
-- script when you're done with the demo.
CREATE OR REPLACE TABLE DMF_DEMO_DB.DQ.DQ_TABLE_SCHEDULE (
  DATABASE_NAME STRING DEFAULT 'DMF_DEMO_DB',
  SCHEMA_NAME   STRING DEFAULT 'SALES',
  TABLE_NAME    STRING NOT NULL,
  DMF_SCHEDULE  STRING NOT NULL
);
INSERT INTO DMF_DEMO_DB.DQ.DQ_TABLE_SCHEDULE (TABLE_NAME, DMF_SCHEDULE) VALUES
  ('STG_VENDOR_FEED', 'TRIGGER_ON_CHANGES'),                    -- checked the moment a new file lands
  ('FACT_LINEITEM',   'USING CRON 0 2 * * * Asia/Kolkata');     -- the big fact: once a night

-- Every measurement, every run (history, audit, trends). Errors are logged too, never dropped.
-- One row per rule per run, tied together by RUN_ID. Columns are copied from DQ_RULES at run time,
-- so history stays readable even if a rule is renamed or deleted later.
CREATE OR REPLACE TABLE DMF_DEMO_DB.DQ.DQ_RESULTS (
  RUN_ID STRING, RULE_ID STRING, RULE_NAME STRING,
  DATABASE_NAME STRING, SCHEMA_NAME STRING, TABLE_NAME STRING,
  DQ_DIMENSION STRING, SEVERITY STRING, METRIC_NAME STRING,
  METRIC_VALUE FLOAT, EXPECTATION STRING,
  STATUS STRING,                                 -- PASS | ISSUE | ERROR
  ERROR_MESSAGE STRING,
  MEASUREMENT_TIME TIMESTAMP_LTZ
);

-- Only what someone must act on, worded for humans.
CREATE OR REPLACE TABLE DMF_DEMO_DB.DQ.DQ_ALERTS (
  ALERT_ID STRING DEFAULT UUID_STRING(), RUN_ID STRING, RULE_ID STRING, SEVERITY STRING,
  TABLE_NAME STRING, STATUS STRING, METRIC_VALUE FLOAT, ALERT_MESSAGE STRING,
  CREATED_AT TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP(),
  ACKNOWLEDGED_BY STRING, ACKNOWLEDGED_AT TIMESTAMP_LTZ      -- room for a simple stewardship workflow
);

-- One row per run: who/what triggered it and the outcome.
CREATE OR REPLACE TABLE DMF_DEMO_DB.DQ.DQ_RUN_LOG (
  RUN_ID STRING, TRIGGERED_BY STRING, STARTED_AT TIMESTAMP_LTZ, FINISHED_AT TIMESTAMP_LTZ,
  RULES_EVALUATED NUMBER, PASSED NUMBER, ISSUES NUMBER, ERRORS NUMBER
);

-- Demo only: the defects we plant in ACT 8 and the result we expect, so the demo can PROVE detection.
-- INJECTED_AT lets VW_DQ_DETECTION_PROOF pick "the first run after the defect landed".
-- In production you would not have this table: nobody plants defects on purpose.
CREATE OR REPLACE TABLE DMF_DEMO_DB.DQ.DQ_DEFECT_LEDGER (
  SCENARIO_ID STRING, RULE_ID STRING, DEFECT_DESCRIPTION STRING,
  ROWS_INJECTED NUMBER, EXPECTED_METRIC NUMBER, EXPECTED_STATUS STRING,
  INJECTED_AT TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP()
);

-- Hand-written custom DMF (business rule across two columns): goods cannot arrive before they ship.
-- Custom DMFs must return a NUMBER and must be deterministic (no CURRENT_TIMESTAMP in the body).
-- Anatomy:
--   T                      a placeholder for "the table this DMF is attached to"
--   TABLE(SHIP_DATE DATE, RECEIPT_DATE DATE)
--                          the columns it receives, matched BY POSITION to the ON (...) list.
--                          Attached ON (L_SHIPDATE, L_RECEIPTDATE), so SHIP_DATE = L_SHIPDATE.
--   RETURNS NUMBER         by convention, the number of bad rows: 0 = healthy
-- Built-in DMFs cover most needs; write a custom one only for a business rule they can't express.
CREATE OR REPLACE DATA METRIC FUNCTION DMF_DEMO_DB.DQ.DQ_RECEIPT_BEFORE_SHIP(
  T TABLE(SHIP_DATE DATE, RECEIPT_DATE DATE))
RETURNS NUMBER
AS 'SELECT COUNT_IF(RECEIPT_DATE < SHIP_DATE) FROM T';


/* =====================================================================================
   ACT 3: PROCEDURES
   WHY      These are the only code in the framework, and they never change when rules change.
            Adding, removing or tuning a rule is always an INSERT or UPDATE on DQ_RULES.
   WHAT     SYNC_DQ_RULES       makes Snowflake match the metadata: attaches new rules, detaches
                                switched-off ones
            RUN_DQ_CHECKS       evaluates every attached rule NOW using Snowflake's native expectation
                                engine and stores the results
            DQ_FAILED_ROWS_SQL  writes the query that lists the failing rows for one rule
            DQ_FAILED_ROWS      runs that query and returns the rows as a table
   HOW      Written in JavaScript (except DQ_FAILED_ROWS) because they loop over rows and build SQL
            text. EXECUTE AS CALLER means they run with YOUR privileges: they can only touch what you
            can touch.
   SAFETY   Table and column names from DQ_RULES are pasted into SQL text, so every name is checked
            against a strict pattern first (letters, digits, underscore). A name like "X; DROP TABLE Y"
            is rejected before any SQL runs. Free-text conditions may not contain a semicolon or
            comment markers (double dash, slash-star).
   EXPECT   "Function created successfully" / "Statement executed successfully" for each.
   ===================================================================================== */

/* SYNC_DQ_RULES: step by step
     1. Load the per-table schedules from DQ_TABLE_SCHEDULE.
     2. Read the rules that need work:
          ACTIVE_FLAG='Y' and APPLIED_FLAG='N'  -> attach
          ACTIVE_FLAG='N' and APPLIED_FLAG='Y'  -> detach
     3. For each rule, binding() turns the row into the DMF name and the ON (...) clause.
     4. Attach: set the table's schedule (once per table per call), create the DMF first for PATTERN
        rules, run ALTER TABLE ... ADD DATA METRIC FUNCTION ... EXPECTATION, then set APPLIED_FLAG='Y'.
        Detach: ALTER TABLE ... DROP DATA METRIC FUNCTION, drop a generated PATTERN DMF, set 'N'.
     5. A failure is stored in LAST_ERROR for that rule and the loop carries on with the next one.
   Returns e.g. "Attached: 19. Detached: 0. Errors: none". Safe to call any time: with nothing to do
   it returns "Attached: 0. Detached: 0". */

CREATE OR REPLACE PROCEDURE DMF_DEMO_DB.DQ.SYNC_DQ_RULES()
RETURNS STRING LANGUAGE JAVASCRIPT EXECUTE AS CALLER AS
$$
const FW = 'DMF_DEMO_DB.DQ';                 // where rules, results and custom DMFs live
const DEFAULT_SCHEDULE = '60 MINUTE';        // for tables not listed in DQ_TABLE_SCHEDULE
const ID = /^[A-Za-z_][A-Za-z0-9_]*$/;       // identifiers get pasted into SQL, so only these characters
const isId = v => typeof v === 'string' && ID.test(v);
const UNSAFE = /;|--|\/\*|\$\$/;             // never allowed in free-text conditions
const EXPECTATION_OK = /^[A-Za-z0-9_\s<>=!.()+\-*\/]+$/;
const sqlStr = s => String(s).replace(/\\/g, '\\\\').replace(/'/g, "''");   // safe inside '...'
const q = (sql, binds) => snowflake.execute({sqlText: sql, binds: binds || []});
const splitIds = s => (s || '').split(',').map(x => x.trim()).filter(x => x.length);

// Turn one metadata row into the exact DMF + ON (...) clause Snowflake needs.
// Returns {tbl, dmf, on} plus, for PATTERN rules, the CREATE and DROP statements for their DMF.
// The examples in each case show what the generated ON (...) looks like.
function binding(r) {
  const cols = splitIds(r.COLUMN_NAMES);
  if (![r.RULE_ID, r.DATABASE_NAME, r.SCHEMA_NAME, r.TABLE_NAME].every(isId) || !cols.every(isId))
    throw new Error('bad identifier in rule definition');
  if (!EXPECTATION_OK.test(r.EXPECTATION || '') || !/\bVALUE\b/i.test(r.EXPECTATION))
    throw new Error('EXPECTATION must be a simple condition on VALUE, e.g. VALUE = 0');
  const tbl = `${r.DATABASE_NAME}.${r.SCHEMA_NAME}.${r.TABLE_NAME}`;
  const single = () => { if (cols.length !== 1) throw new Error(r.CHECK_TYPE + ' needs exactly one column'); return cols[0]; };

  switch (r.CHECK_TYPE) {
    case 'SYSTEM':
      // Snowflake's own DMF.     SNOWFLAKE.CORE.NULL_COUNT ON (C_PHONE)
      // Table-level metrics have no columns:  SNOWFLAKE.CORE.ROW_COUNT ON ()
      if (!isId(r.DMF_NAME)) throw new Error('bad DMF_NAME');
      return {tbl, dmf: 'SNOWFLAKE.CORE.' + r.DMF_NAME, on: cols.join(', ')};

    case 'CUSTOM':
      // Our own DMF, created in the DQ schema.  DMF_DEMO_DB.DQ.DQ_RECEIPT_BEFORE_SHIP ON (L_SHIPDATE, L_RECEIPTDATE)
      if (!isId(r.DMF_NAME) || !cols.length) throw new Error('CUSTOM needs DMF_NAME and COLUMN_NAMES');
      return {tbl, dmf: `${FW}.${r.DMF_NAME}`, on: cols.join(', ')};

    case 'ACCEPTED_VALUES': {
      // Snowflake's syntax wants a lambda: ON (col, col -> condition)
      //   ON (O_ORDERSTATUS, O_ORDERSTATUS -> O_ORDERSTATUS IN ('F','O','P'))
      // The DMF counts the rows where the condition is FALSE.
      const c = single();
      if (!r.RULE_ARG || UNSAFE.test(r.RULE_ARG)) throw new Error('RULE_ARG must hold a safe condition');
      return {tbl, dmf: 'SNOWFLAKE.CORE.ACCEPTED_VALUES', on: `${c}, ${c} -> ${r.RULE_ARG}`};
    }

    case 'PATTERN': {
      // Snowflake has no generic regex DMF, so we GENERATE one per rule, named DQ_PATTERN_<RULE_ID>.
      // Body: count non-NULL values that do NOT match the regex. Generated statement, e.g.:
      //   CREATE OR REPLACE DATA METRIC FUNCTION DMF_DEMO_DB.DQ.DQ_PATTERN_CUST_PHONE_FORMAT(T TABLE(V VARCHAR))
      //   RETURNS NUMBER AS 'SELECT COUNT_IF(V IS NOT NULL AND NOT REGEXP_LIKE(V, ''[0-9]{2}-...'')) FROM T'
      // The regex sits inside two levels of SQL string literal (the function body, and the regex
      // string inside it), so quotes and backslashes are escaped twice: sqlStr(...) of sqlStr(...).
      const c = single();
      if (!r.RULE_ARG) throw new Error('RULE_ARG must hold the regex');
      const dmf = `${FW}.DQ_PATTERN_${r.RULE_ID}`;
      const body = `SELECT COUNT_IF(V IS NOT NULL AND NOT REGEXP_LIKE(V, '${sqlStr(r.RULE_ARG)}')) FROM T`;
      return {tbl, dmf, on: c,
              create: `CREATE OR REPLACE DATA METRIC FUNCTION ${dmf}(T TABLE(V VARCHAR)) RETURNS NUMBER AS '${sqlStr(body)}'`,
              drop:   `DROP FUNCTION IF EXISTS ${dmf}(TABLE(VARCHAR))`};
    }

    case 'REFERENTIAL': {
      // Child columns, then TABLE(parent(parent columns)), in the same order:
      //   single key:   ON (O_CUSTKEY, TABLE(DMF_DEMO_DB.SALES.DIM_CUSTOMER(C_CUSTKEY)))
      //   compound key: ON (L_PARTKEY, L_SUPPKEY, TABLE(DMF_DEMO_DB.SALES.DIM_PARTSUPP(PS_PARTKEY, PS_SUPPKEY)))
      // Returns the number of child rows with no matching parent; NULL keys are not counted.
      // A short REF_TABLE is completed with the rule's own database and schema.
      const refCols = splitIds(r.REF_COLUMNS);
      const parts = (r.REF_TABLE || '').split('.');
      if (!cols.length || refCols.length !== cols.length || !refCols.every(isId) || parts.length > 3 || !parts.every(isId))
        throw new Error('REFERENTIAL needs REF_TABLE and one REF_COLUMN per column');
      const ref = parts.length === 3 ? r.REF_TABLE
                : parts.length === 2 ? `${r.DATABASE_NAME}.${r.REF_TABLE}`
                : `${r.DATABASE_NAME}.${r.SCHEMA_NAME}.${r.REF_TABLE}`;
      return {tbl, dmf: 'SNOWFLAKE.CORE.REFERENTIAL_INTEGRITY_COUNT',
              on: `${cols.join(', ')}, TABLE(${ref}(${refCols.join(', ')}))`};
    }

    default: throw new Error('unknown CHECK_TYPE ' + r.CHECK_TYPE);
  }
}

// ---- Step 1: schedules per table, keyed "DB.SCHEMA.TABLE" in upper case
const sched = new Map();
const srs = q(`SELECT DATABASE_NAME, SCHEMA_NAME, TABLE_NAME, DMF_SCHEDULE FROM ${FW}.DQ_TABLE_SCHEDULE`);
while (srs.next()) sched.set([1, 2, 3].map(i => srs.getColumnValue(i)).join('.').toUpperCase(), srs.getColumnValue(4));

// ---- Step 2: work to do: active-but-not-attached (attach) and inactive-but-attached (detach).
// The rows are read into an array first, so the loop below can run other statements safely.
const cols =['RULE_ID','DATABASE_NAME','SCHEMA_NAME','TABLE_NAME','COLUMN_NAMES','CHECK_TYPE','DMF_NAME',
              'RULE_ARG','REF_TABLE','REF_COLUMNS','EXPECTATION','ACTIVE_FLAG'];
const rs = q(`SELECT ${cols.join(', ')} FROM ${FW}.DQ_RULES
              WHERE (ACTIVE_FLAG = 'Y' AND APPLIED_FLAG = 'N') OR (ACTIVE_FLAG = 'N' AND APPLIED_FLAG = 'Y')
              ORDER BY RULE_ID`);
const todo = [];
while (rs.next()) { const r = {}; cols.forEach((c, i) => r[c] = rs.getColumnValue(i + 1)); todo.push(r); }

// ---- Steps 3-5: attach or detach each rule; one rule's failure never stops the others
let attached = 0, detached = 0;
const errors = [], scheduled = new Set();
for (const r of todo) {
  try {
    const b = binding(r);                                    // step 3: row -> DMF + ON (...)
    if (r.ACTIVE_FLAG === 'Y') {                             // step 4a: attach
      if (!scheduled.has(b.tbl)) {                           // a table needs a schedule before DMFs can attach
        const s = sched.get(b.tbl.toUpperCase()) || DEFAULT_SCHEDULE;
        q(`ALTER TABLE ${b.tbl} SET DATA_METRIC_SCHEDULE = '${sqlStr(s)}'`);
        scheduled.add(b.tbl);
      }
      if (b.create) q(b.create);                             // PATTERN rules: generate their DMF first
      q(`ALTER TABLE ${b.tbl} ADD DATA METRIC FUNCTION ${b.dmf} ON (${b.on}) EXPECTATION ${r.RULE_ID} (${r.EXPECTATION})`);
      q(`UPDATE ${FW}.DQ_RULES SET APPLIED_FLAG = 'Y', ATTACHED_AT = CURRENT_TIMESTAMP(), RESOLVED_DMF = ?, LAST_ERROR = NULL
         WHERE RULE_ID = ?`, [b.dmf, r.RULE_ID]);
      attached++;
    } else {                                                 // step 4b: detach (same ON clause as attach)
      q(`ALTER TABLE ${b.tbl} DROP DATA METRIC FUNCTION ${b.dmf} ON (${b.on})`);
      if (b.drop) q(b.drop);
      q(`UPDATE ${FW}.DQ_RULES SET APPLIED_FLAG = 'N', ATTACHED_AT = NULL, LAST_ERROR = NULL WHERE RULE_ID = ?`, [r.RULE_ID]);
      detached++;
    }
  } catch (e) {                                              // step 5: remember why, keep going
    errors.push(r.RULE_ID + ': ' + e.message);
    try { q(`UPDATE ${FW}.DQ_RULES SET LAST_ERROR = ? WHERE RULE_ID = ?`, [String(e.message).substring(0, 2000), r.RULE_ID]); } catch (ignored) {}
  }
}
return `Attached: ${attached}. Detached: ${detached}. Errors: ${errors.length ? errors.join(' | ') : 'none'}`;
$$;


/* RUN_DQ_CHECKS: step by step
     1. Create a RUN_ID and log the start in DQ_RUN_LOG. TRIGGERED_BY is a free label
        ('BASELINE', 'AFTER_FIX', 'TASK'...) that shows up in the trend view.
     2. Read all active, attached rules and group them by table.
     3. For each table, ONE call to SYSTEM$EVALUATE_DATA_QUALITY_EXPECTATIONS: Snowflake runs every
        DMF on that table right now and returns, per expectation, the metric VALUE and whether the
        expectation is violated. One call covers every rule type (system, custom, pattern, accepted
        values, referential integrity), so there is no special-case code per type.
     4. Match each answer back to its rule by expectation name (= RULE_ID) and decide the status:
          Snowflake says violated = FALSE                        -> PASS
          Snowflake says violated = TRUE                         -> ISSUE
          violated is NULL, rule missing from the answer, or the
          whole table call failed                                -> ERROR (never silently PASS)
     5. Write every result to DQ_RESULTS; write ISSUE and ERROR to DQ_ALERTS with a readable message
        that includes severity and business impact.
     6. Stamp LAST_RUN_AT on the rules and close the run log row with the totals.
   Returns e.g. "Run 3f2a... | Rules: 19 | Pass: 4 | Issues: 15 | Errors: 0". */
CREATE OR REPLACE PROCEDURE DMF_DEMO_DB.DQ.RUN_DQ_CHECKS(TRIGGERED_BY STRING DEFAULT 'MANUAL')
RETURNS STRING LANGUAGE JAVASCRIPT EXECUTE AS CALLER AS
$$
const FW = 'DMF_DEMO_DB.DQ';
const ID = /^[A-Za-z_][A-Za-z0-9_]*$/;
const q = (sql, binds) => snowflake.execute({sqlText: sql, binds: binds || []});
// ---- Step 1: new run id, log the start
const r1 = q('SELECT UUID_STRING()'); r1.next();
const runId = r1.getColumnValue(1);
q(`INSERT INTO ${FW}.DQ_RUN_LOG (RUN_ID, TRIGGERED_BY, STARTED_AT) VALUES (?, ?, CURRENT_TIMESTAMP())`, [runId, TRIGGERED_BY]);

// ---- Step 2: active + attached rules, grouped by fully qualified table name
const cols = ['RULE_ID','RULE_NAME','DATABASE_NAME','SCHEMA_NAME','TABLE_NAME','DQ_DIMENSION','SEVERITY',
              'RESOLVED_DMF','EXPECTATION','BUSINESS_IMPACT'];
const rs = q(`SELECT ${cols.join(', ')} FROM ${FW}.DQ_RULES
              WHERE ACTIVE_FLAG = 'Y' AND APPLIED_FLAG = 'Y' ORDER BY TABLE_NAME, RULE_ID`);
const byTable = new Map();
while (rs.next()) {
  const r = {}; cols.forEach((c, i) => r[c] = rs.getColumnValue(i + 1));
  const fq = `${r.DATABASE_NAME}.${r.SCHEMA_NAME}.${r.TABLE_NAME}`;
  if (!byTable.has(fq)) byTable.set(fq, []);
  byTable.get(fq).push(r);
}

let pass = 0, issues = 0, errs = 0;
for (const [fq, rules] of byTable) {
  // ---- Step 3: one evaluation call per table; answers go into `found`, keyed by expectation name
  const found = new Map();
  let tableError = null;
  try {
    if (!fq.split('.').every(p => ID.test(p))) throw new Error('bad identifier');
    const st = snowflake.createStatement({sqlText:
      `SELECT * FROM TABLE(SYSTEM$EVALUATE_DATA_QUALITY_EXPECTATIONS(REF_ENTITY_NAME => '${fq}'))`});
    const res = st.execute();
    const idx = {};                                           // find output columns by name, whatever their case
    for (let i = 1; i <= st.getColumnCount(); i++) idx[st.getColumnName(i).toUpperCase()] = i;
    ['EXPECTATION_NAME', 'VALUE', 'EXPECTATION_VIOLATED'].forEach(n => { if (!idx[n]) throw new Error('missing output column ' + n); });
    while (res.next()) {
      found.set(String(res.getColumnValue(idx.EXPECTATION_NAME)).toUpperCase(),
                {value: res.getColumnValue(idx.VALUE), violated: res.getColumnValue(idx.EXPECTATION_VIOLATED)});
    }
  } catch (e) { tableError = e.message; }

  // ---- Step 4: decide each rule's status from Snowflake's answer
  for (const r of rules) {
    let status, value = null, err = null;
    const hit = found.get(String(r.RULE_ID).toUpperCase());   // unquoted names are stored upper case
    if (tableError)  { status = 'ERROR'; err = 'Table evaluation failed: ' + tableError; }
    else if (!hit)   { status = 'ERROR'; err = 'Expectation not found on the table. Was the table replaced? Run DMF_DEMO_DB.DQ.SYNC_DQ_RULES() after resetting APPLIED_FLAG.'; }
    else {
      value = (hit.value === null || hit.value === undefined) ? null : Number(hit.value);
      if (value !== null && isNaN(value)) value = null;
      if (hit.violated === null || hit.violated === undefined) { status = 'ERROR'; err = 'Snowflake could not evaluate the expectation'; }
      else status = hit.violated ? 'ISSUE' : 'PASS';
    }
    if (status === 'PASS') pass++; else if (status === 'ISSUE') issues++; else errs++;

    // ---- Step 5: always log the result; log an alert for anything that is not PASS
    q(`INSERT INTO ${FW}.DQ_RESULTS (RUN_ID, RULE_ID, RULE_NAME, DATABASE_NAME, SCHEMA_NAME, TABLE_NAME, DQ_DIMENSION,
         SEVERITY, METRIC_NAME, METRIC_VALUE, EXPECTATION, STATUS, ERROR_MESSAGE, MEASUREMENT_TIME)
       VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,CURRENT_TIMESTAMP())`,
      [runId, r.RULE_ID, r.RULE_NAME, r.DATABASE_NAME, r.SCHEMA_NAME, r.TABLE_NAME, r.DQ_DIMENSION,
       r.SEVERITY, r.RESOLVED_DMF, value, r.EXPECTATION, status, err]);

    if (status !== 'PASS') {
      const msg = status === 'ISSUE'
        ? `[${r.SEVERITY}] ${r.RULE_NAME} on ${r.TABLE_NAME}: measured ${value}, expected ${r.EXPECTATION}. Impact: ${r.BUSINESS_IMPACT || 'n/a'}`
        : `[${r.SEVERITY}] ${r.RULE_NAME} on ${r.TABLE_NAME}: check could not run. ${err}`;
      q(`INSERT INTO ${FW}.DQ_ALERTS (RUN_ID, RULE_ID, SEVERITY, TABLE_NAME, STATUS, METRIC_VALUE, ALERT_MESSAGE)
         VALUES (?,?,?,?,?,?,?)`, [runId, r.RULE_ID, r.SEVERITY, r.TABLE_NAME, status, value, msg]);
    }
  }
}
// ---- Step 6: stamp the rules and close the run
q(`UPDATE ${FW}.DQ_RULES SET LAST_RUN_AT = CURRENT_TIMESTAMP() WHERE ACTIVE_FLAG = 'Y' AND APPLIED_FLAG = 'Y'`);
q(`UPDATE ${FW}.DQ_RUN_LOG SET FINISHED_AT = CURRENT_TIMESTAMP(), RULES_EVALUATED = ?, PASSED = ?, ISSUES = ?, ERRORS = ?
   WHERE RUN_ID = ?`, [pass + issues + errs, pass, issues, errs, runId]);
return `Run ${runId} | Rules: ${pass + issues + errs} | Pass: ${pass} | Issues: ${issues} | Errors: ${errs}`;
$$;


/* DQ_FAILED_ROWS_SQL: builds the query that lists the failing rows for one rule, and returns it as
   text (so you can also show exactly what it runs). A DMF only returns a COUNT; this procedure
   turns that count back into the rows behind it. The strategy depends on the rule:
     DRILLDOWN_FILTER set on the rule      SELECT * FROM table WHERE <filter>            (any type)
     SYSTEM NULL/BLANK/DUPLICATE checks    SYSTEM$DATA_METRIC_SCAN, Snowflake's own row finder
     ACCEPTED_VALUES                       SYSTEM$DATA_METRIC_SCAN with the condition
     PATTERN                               rows whose value is not NULL and fails REGEXP_LIKE
     REFERENTIAL                           child rows with NOT EXISTS a matching parent (anti-join)
     table-level metrics (ROW_COUNT, FRESHNESS)  no single rows to list; returns an explanation
   MAX_ROWS caps the output (default 1000). */
CREATE OR REPLACE PROCEDURE DMF_DEMO_DB.DQ.DQ_FAILED_ROWS_SQL(RULE_ID STRING, MAX_ROWS FLOAT DEFAULT 1000)
RETURNS STRING LANGUAGE JAVASCRIPT EXECUTE AS CALLER AS
$$
const FW = 'DMF_DEMO_DB.DQ';
const ID = /^[A-Za-z_][A-Za-z0-9_]*$/;
const isId = v => typeof v === 'string' && ID.test(v);
const UNSAFE = /;|--|\/\*|\$\$/;
const sqlStr = s => String(s).replace(/\\/g, '\\\\').replace(/'/g, "''");
const splitIds = s => (s || '').split(',').map(x => x.trim()).filter(x => x.length);
const SCAN_OK = ['NULL_COUNT', 'NULL_PERCENT', 'BLANK_COUNT', 'BLANK_PERCENT', 'DUPLICATE_COUNT'];  // supported by SYSTEM$DATA_METRIC_SCAN

const cols = ['RULE_ID','DATABASE_NAME','SCHEMA_NAME','TABLE_NAME','COLUMN_NAMES','CHECK_TYPE','DMF_NAME',
              'RULE_ARG','REF_TABLE','REF_COLUMNS','DRILLDOWN_FILTER'];
const rs = snowflake.execute({sqlText: `SELECT ${cols.join(', ')} FROM ${FW}.DQ_RULES WHERE RULE_ID = ?`, binds: [RULE_ID]});
if (!rs.next()) throw new Error('No rule with RULE_ID ' + RULE_ID);
const r = {}; cols.forEach((c, i) => r[c] = rs.getColumnValue(i + 1));
const c = splitIds(r.COLUMN_NAMES);
if (![r.DATABASE_NAME, r.SCHEMA_NAME, r.TABLE_NAME].every(isId) || !c.every(isId)) throw new Error('bad identifier');
const tbl = `${r.DATABASE_NAME}.${r.SCHEMA_NAME}.${r.TABLE_NAME}`;
const lim = Math.max(1, Math.min(100000, Math.floor(MAX_ROWS || 1000)));
const scan = (metric, extra) =>
  `SELECT * FROM TABLE(SYSTEM$DATA_METRIC_SCAN(REF_ENTITY_NAME => '${tbl}', METRIC_NAME => '${metric}', ` +
  `ARGUMENT_NAME => '${c.join(', ')}'${extra || ''})) LIMIT ${lim}`;

if (r.DRILLDOWN_FILTER) {
  if (UNSAFE.test(r.DRILLDOWN_FILTER)) throw new Error('unsafe DRILLDOWN_FILTER');
  return `SELECT * FROM ${tbl} WHERE ${r.DRILLDOWN_FILTER} LIMIT ${lim}`;
}
switch (r.CHECK_TYPE) {
  case 'SYSTEM':
    if (SCAN_OK.includes(r.DMF_NAME)) return scan('SNOWFLAKE.CORE.' + r.DMF_NAME);
    break;
  case 'ACCEPTED_VALUES':
    return scan('SNOWFLAKE.CORE.ACCEPTED_VALUES', `, ARGUMENT_EXPRESSION => '${sqlStr(r.RULE_ARG)}'`);
  case 'PATTERN':
    return `SELECT * FROM ${tbl} WHERE ${c[0]} IS NOT NULL AND NOT REGEXP_LIKE(${c[0]}, '${sqlStr(r.RULE_ARG)}') LIMIT ${lim}`;
  case 'REFERENTIAL': {
    const rc = splitIds(r.REF_COLUMNS);
    const parts = (r.REF_TABLE || '').split('.');
    if (!rc.every(isId) || !parts.every(isId) || rc.length !== c.length) throw new Error('bad reference definition');
    const ref = parts.length === 3 ? r.REF_TABLE : parts.length === 2 ? `${r.DATABASE_NAME}.${r.REF_TABLE}`
              : `${r.DATABASE_NAME}.${r.SCHEMA_NAME}.${r.REF_TABLE}`;
    const notNull = c.map(x => `f.${x} IS NOT NULL`).join(' AND ');
    const join = c.map((x, i) => `p.${rc[i]} = f.${x}`).join(' AND ');
    return `SELECT f.* FROM ${tbl} f WHERE ${notNull} AND NOT EXISTS (SELECT 1 FROM ${ref} p WHERE ${join}) LIMIT ${lim}`;
  }
}
return `SELECT '${sqlStr(r.RULE_ID)} is a table-level metric, so there are no individual failing rows to list.' AS INFO`;
$$;

/* DQ_FAILED_ROWS: runs the SQL above and returns the failing rows as a table.
   Written in Snowflake Scripting (SQL) because only SQL procedures can RETURN TABLE() with columns
   decided at run time (each rule's table has different columns). Steps:
     1. CALL the JavaScript procedure, which returns the query text.
     2. Read that text from the CALL's result with RESULT_SCAN(LAST_QUERY_ID()).
     3. EXECUTE IMMEDIATE the query into a RESULTSET and return it as a table.
   Usage: CALL DMF_DEMO_DB.DQ.DQ_FAILED_ROWS('ORD_CUSTOMER_FK'); */
CREATE OR REPLACE PROCEDURE DMF_DEMO_DB.DQ.DQ_FAILED_ROWS(RULE_ID STRING)
RETURNS TABLE()
LANGUAGE SQL EXECUTE AS CALLER AS
$$
DECLARE
  q  STRING;
  rs RESULTSET;
BEGIN
  CALL DMF_DEMO_DB.DQ.DQ_FAILED_ROWS_SQL(:RULE_ID, 1000);
  SELECT $1 INTO :q FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()));
  rs := (EXECUTE IMMEDIATE :q);
  RETURN TABLE(rs);
END;
$$;


/* =====================================================================================
   ACT 4: REPORTING VIEWS
   WHY      Raw results are one row per rule per run. People want answers: "what's the status now?",
            "how healthy is each table?", "is it getting better?", "what do I fix first?".
   WHAT     VW_DQ_LATEST           current status of every active rule (the base for all the others)
            VW_DQ_SCORECARD        % of rules passing, per table and overall
            VW_DQ_BY_DIMENSION     the same, per quality dimension
            VW_DQ_TREND            score per run over time
            VW_DQ_OPEN_ALERTS      failures from the latest run (the "inbox")
            VW_DQ_DETECTION_PROOF  demo only: planted defects vs what was detected
   EXPECT   Views are created instantly. They return rows once rules exist and a run has happened.
   ===================================================================================== */

-- Current status per rule (extension-claude-mcp builds a semantic view on it).
-- Keyed by RULE_ID, so same-named tables in different schemas no longer collide.
-- How it works:
--   * The inner query keeps only the NEWEST result per rule: ROW_NUMBER() numbers each rule's results
--     from newest (1) to oldest, and QUALIFY ... = 1 keeps row 1. (QUALIFY filters on a window
--     function the way HAVING filters on an aggregate.)
--   * LEFT JOIN from DQ_RULES so a rule that has never run still appears, as NOT_RUN.
--   * Only ACTIVE rules are shown; switched-off rules drop out of every report.
CREATE OR REPLACE VIEW DMF_DEMO_DB.DQ.VW_DQ_LATEST AS
SELECT r.RULE_ID, r.RULE_NAME, r.DQ_DIMENSION, r.SEVERITY, r.OWNER,
       r.DATABASE_NAME, r.SCHEMA_NAME, r.TABLE_NAME, r.COLUMN_NAMES, r.CHECK_TYPE, r.EXPECTATION,
       x.METRIC_VALUE                      AS METRIC_COUNT,
       x.MEASUREMENT_TIME,
       COALESCE(x.STATUS, 'NOT_RUN')       AS QUALITY_STATUS,      -- PASS | ISSUE | ERROR | NOT_RUN
       x.ERROR_MESSAGE,
       r.BUSINESS_IMPACT
FROM DMF_DEMO_DB.DQ.DQ_RULES r
LEFT JOIN (
  SELECT * FROM DMF_DEMO_DB.DQ.DQ_RESULTS
  QUALIFY ROW_NUMBER() OVER (PARTITION BY RULE_ID ORDER BY MEASUREMENT_TIME DESC) = 1
) x ON x.RULE_ID = r.RULE_ID
WHERE r.ACTIVE_FLAG = 'Y';

-- Scorecard per table plus an overall row. Weighted score counts a CRITICAL rule 4x a LOW one.
--   DQ_SCORE_PCT        = passed rules / measured rules (ERROR and NOT_RUN are left out and shown in
--                         NOT_EVALUATED, so a broken check can't make the score look better or worse)
--   WEIGHTED_SCORE_PCT  = the same with weights CRITICAL 4, HIGH 3, MEDIUM 2, LOW 1. Example: one failing
--                         CRITICAL rule out of 3 CRITICAL + 1 LOW drops the weighted score to 9/13 = 69.2%,
--                         while the plain score says 75%.
--   GROUPING SETS ((TABLE_NAME), ()) produces one row per table PLUS one grand-total row (where
--   TABLE_NAME is NULL), which COALESCE labels '** ALL TABLES **'.
CREATE OR REPLACE VIEW DMF_DEMO_DB.DQ.VW_DQ_SCORECARD AS
SELECT COALESCE(TABLE_NAME, '** ALL TABLES **')                       AS TABLE_NAME,
       COUNT(*)                                                         AS RULES,
       COUNT_IF(QUALITY_STATUS = 'PASS')                                AS PASSED,
       COUNT_IF(QUALITY_STATUS = 'ISSUE')                               AS ISSUES,
       COUNT_IF(QUALITY_STATUS = 'ISSUE' AND SEVERITY = 'CRITICAL')     AS CRITICAL_ISSUES,
       COUNT_IF(QUALITY_STATUS IN ('ERROR', 'NOT_RUN'))                 AS NOT_EVALUATED,
       ROUND(100 * COUNT_IF(QUALITY_STATUS = 'PASS')
             / NULLIF(COUNT_IF(QUALITY_STATUS IN ('PASS', 'ISSUE')), 0), 1)               AS DQ_SCORE_PCT,
       ROUND(100 * SUM(IFF(QUALITY_STATUS = 'PASS', SEVERITY_WEIGHT, 0))
             / NULLIF(SUM(IFF(QUALITY_STATUS IN ('PASS', 'ISSUE'), SEVERITY_WEIGHT, 0)), 0), 1) AS WEIGHTED_SCORE_PCT
FROM (SELECT *, DECODE(SEVERITY, 'CRITICAL', 4, 'HIGH', 3, 'MEDIUM', 2, 1) AS SEVERITY_WEIGHT
      FROM DMF_DEMO_DB.DQ.VW_DQ_LATEST)
GROUP BY GROUPING SETS ((TABLE_NAME), ());

-- Same scorecard by DQ dimension (the language data governance teams use): e.g. "Integrity 33%"
-- tells business stakeholders the problem is broken relationships, not missing values.
CREATE OR REPLACE VIEW DMF_DEMO_DB.DQ.VW_DQ_BY_DIMENSION AS
SELECT DQ_DIMENSION,
       COUNT(*)                            AS RULES,
       COUNT_IF(QUALITY_STATUS = 'PASS')   AS PASSED,
       COUNT_IF(QUALITY_STATUS = 'ISSUE')  AS ISSUES,
       ROUND(100 * COUNT_IF(QUALITY_STATUS = 'PASS')
             / NULLIF(COUNT_IF(QUALITY_STATUS IN ('PASS', 'ISSUE')), 0), 1) AS DQ_SCORE_PCT
FROM DMF_DEMO_DB.DQ.VW_DQ_LATEST
GROUP BY DQ_DIMENSION;

-- Score per run over time (shows the dip after the bad load and the recovery after the fix).
-- Reads DQ_RUN_LOG, whose totals RUN_DQ_CHECKS writes when a run finishes; unfinished runs are skipped.
CREATE OR REPLACE VIEW DMF_DEMO_DB.DQ.VW_DQ_TREND AS
SELECT RUN_ID, TRIGGERED_BY, STARTED_AT, RULES_EVALUATED, PASSED, ISSUES, ERRORS,
       ROUND(100 * PASSED / NULLIF(PASSED + ISSUES, 0), 1) AS DQ_SCORE_PCT
FROM DMF_DEMO_DB.DQ.DQ_RUN_LOG
WHERE FINISHED_AT IS NOT NULL;

-- Alerts from the most recent run only (the "inbox"). Older alerts stay in DQ_ALERTS for history.
-- Setting ACKNOWLEDGED_AT on an alert (a steward saying "I'm on it") removes it from this view:
--   UPDATE DQ.DQ_ALERTS SET ACKNOWLEDGED_BY = CURRENT_USER(), ACKNOWLEDGED_AT = CURRENT_TIMESTAMP()
--   WHERE ALERT_ID = '<id>';
CREATE OR REPLACE VIEW DMF_DEMO_DB.DQ.VW_DQ_OPEN_ALERTS AS
SELECT a.SEVERITY, a.TABLE_NAME, a.RULE_ID, a.STATUS, a.METRIC_VALUE, a.ALERT_MESSAGE, a.CREATED_AT
FROM DMF_DEMO_DB.DQ.DQ_ALERTS a
WHERE a.RUN_ID = (SELECT RUN_ID FROM DMF_DEMO_DB.DQ.DQ_RUN_LOG WHERE FINISHED_AT IS NOT NULL
                  ORDER BY STARTED_AT DESC LIMIT 1)
  AND a.ACKNOWLEDGED_AT IS NULL;

-- Demo proof: for every planted defect, what did the FIRST run after the defect landed report?
-- (Using the first run after injection keeps this view meaningful even after ACT 11 fixes the data.)
-- VERDICT:
--   MATCH                   status and (where given) the exact count are as expected
--   CAUGHT, COUNT DIFFERS   the rule fired as expected but with a different number: investigate
--   MISSED                  the status is wrong (a defect not caught, or a false alarm on a control)
--   NOT RUN YET             no run since the defect was planted (D16 until ACT 10)
CREATE OR REPLACE VIEW DMF_DEMO_DB.DQ.VW_DQ_DETECTION_PROOF AS
SELECT d.SCENARIO_ID, d.RULE_ID, r.RULE_NAME, d.DEFECT_DESCRIPTION,
       d.ROWS_INJECTED, d.EXPECTED_METRIC, f.METRIC_VALUE AS DETECTED_METRIC,
       d.EXPECTED_STATUS, f.STATUS AS DETECTED_STATUS,
       CASE WHEN f.STATUS IS NULL                    THEN 'NOT RUN YET'
            WHEN f.STATUS <> d.EXPECTED_STATUS       THEN 'MISSED'
            WHEN d.EXPECTED_METRIC IS NOT NULL
             AND f.METRIC_VALUE <> d.EXPECTED_METRIC THEN 'CAUGHT, COUNT DIFFERS'
            ELSE 'MATCH' END                         AS VERDICT
FROM DMF_DEMO_DB.DQ.DQ_DEFECT_LEDGER d
LEFT JOIN DMF_DEMO_DB.DQ.DQ_RULES r ON r.RULE_ID = d.RULE_ID
LEFT JOIN (
  SELECT l.SCENARIO_ID, l.RULE_ID, x.METRIC_VALUE, x.STATUS
  FROM DMF_DEMO_DB.DQ.DQ_DEFECT_LEDGER l
  JOIN DMF_DEMO_DB.DQ.DQ_RESULTS x ON x.RULE_ID = l.RULE_ID AND x.MEASUREMENT_TIME >= l.INJECTED_AT
  QUALIFY ROW_NUMBER() OVER (PARTITION BY l.SCENARIO_ID, l.RULE_ID ORDER BY x.MEASUREMENT_TIME) = 1
) f ON f.SCENARIO_ID = d.SCENARIO_ID AND f.RULE_ID = d.RULE_ID;


/* =====================================================================================
   ACT 5: REGISTER THE RULES. THIS IS THE WHOLE CONFIGURATION.
   WHY      This is the key point: 19 rows replace 19 hand-written ALTER TABLE scripts.
            A data steward can read every rule here: what is checked, where, the threshold, who owns
            it, and why it matters.
   WHAT     Five INSERTs, grouped by CHECK_TYPE so each group only fills the columns it needs
            (columns left out take their defaults: DMF_DEMO_DB, SALES, EXPECTATION 'VALUE = 0',
            ACTIVE_FLAG 'Y', APPLIED_FLAG 'N').
   EXPECT   19 rows inserted. Nothing is attached to any table yet; that happens in ACT 6.
   QUOTES   Inside a SQL string a single quote is written twice, so 'IN (''F'',''O'')' stores
            IN ('F','O').
   ===================================================================================== */

-- Snowflake's built-in DMFs (completeness, uniqueness, format validity, timeliness, volume).
--   DUPLICATE_COUNT      rows whose value appears more than once
--   NULL_COUNT           rows where the column is NULL
--   NULL_PERCENT         % of rows where the column is NULL (threshold 1% = a tolerance, not zero)
--   INVALID_EMAIL_COUNT  values that are not a valid email address (Snowflake's own validator)
--   NEGATIVE_COUNT       values below zero
--   ROW_COUNT            rows in the table (no column: COLUMN_NAMES is '')
--   FRESHNESS            seconds since the newest LOAD_TS (86400 = 24 hours)
-- DRILLDOWN_FILTER is only needed where Snowflake's row finder (SYSTEM$DATA_METRIC_SCAN) does not
-- support the DMF; it tells DQ_FAILED_ROWS how to list the bad rows.
INSERT INTO DMF_DEMO_DB.DQ.DQ_RULES (RULE_ID, RULE_NAME, DQ_DIMENSION, SEVERITY, OWNER, TABLE_NAME, COLUMN_NAMES,
                         CHECK_TYPE, DMF_NAME, EXPECTATION, DRILLDOWN_FILTER, BUSINESS_IMPACT) VALUES
 ('CUST_PK_UNIQUE',        'Customer key is unique',                  'Uniqueness',   'CRITICAL', 'Customer MDM',     'DIM_CUSTOMER',    'C_CUSTKEY',
  'SYSTEM', 'DUPLICATE_COUNT',     'VALUE = 0',       NULL,
  'Duplicate customers fan out every join and double-count revenue in reports.'),
 ('CUST_PHONE_NOT_NULL',   'Customer phone is populated',             'Completeness', 'HIGH',     'CRM team',         'DIM_CUSTOMER',    'C_PHONE',
  'SYSTEM', 'NULL_COUNT',          'VALUE = 0',       NULL,
  'Customers without a phone cannot be reached by service or collections.'),
 ('CUST_ADDRESS_NULL_PCT', 'Missing addresses stay under 1%',         'Completeness', 'LOW',      'CRM team',         'DIM_CUSTOMER',    'C_ADDRESS',
  'SYSTEM', 'NULL_PERCENT',        'VALUE < 1',       NULL,
  'A few gaps are tolerated; above 1% shipping and invoicing start to fail.'),
 ('CUST_EMAIL_VALID',      'Customer email is a valid address',       'Validity',     'HIGH',     'Marketing ops',    'DIM_CUSTOMER',    'C_EMAIL',
  'SYSTEM', 'INVALID_EMAIL_COUNT', 'VALUE = 0',       'C_EMAIL NOT LIKE ''%@%.%''',
  'Invalid emails bounce campaigns and damage our sender reputation.'),
 ('ORD_PK_UNIQUE',         'Order key is unique',                     'Uniqueness',   'CRITICAL', 'Order management', 'FACT_ORDERS',     'O_ORDERKEY',
  'SYSTEM', 'DUPLICATE_COUNT',     'VALUE = 0',       NULL,
  'Duplicate orders inflate bookings and revenue.'),
 ('ORD_NO_NEGATIVE_PRICE', 'Order total is never negative',           'Validity',     'CRITICAL', 'Finance',          'FACT_ORDERS',     'O_TOTALPRICE',
  'SYSTEM', 'NEGATIVE_COUNT',      'VALUE = 0',       'O_TOTALPRICE < 0',
  'Negative totals understate revenue in finance reporting.'),
 ('ORD_VOLUME',            'Orders table holds a full load',          'Volume',       'HIGH',     'Data engineering', 'FACT_ORDERS',     '',
  'SYSTEM', 'ROW_COUNT',           'VALUE > 1000000', NULL,
  'A sudden drop means a load was truncated or failed.'),
 ('FEED_FRESHNESS',        'Vendor feed loaded in the last 24 hours', 'Timeliness',   'HIGH',     'Supply chain',     'STG_VENDOR_FEED', 'LOAD_TS',
  'SYSTEM', 'FRESHNESS',           'VALUE < 86400',   NULL,
  'Stale inventory data drives wrong replenishment orders.'),
 ('FEED_VOLUME',           'Vendor feed has at least 4,000 rows',     'Volume',       'HIGH',     'Supply chain',     'STG_VENDOR_FEED', '',
  'SYSTEM', 'ROW_COUNT',           'VALUE >= 4000',   NULL,
  'A partial file silently drops products from planning.');

-- Domain (allowed values) checks. RULE_ARG is the condition a GOOD row satisfies; Snowflake counts
-- the rows where it is false. Comparisons are case-sensitive ('building' is not 'BUILDING').
INSERT INTO DMF_DEMO_DB.DQ.DQ_RULES (RULE_ID, RULE_NAME, DQ_DIMENSION, SEVERITY, OWNER, TABLE_NAME, COLUMN_NAMES,
                         CHECK_TYPE, RULE_ARG, BUSINESS_IMPACT) VALUES
 ('CUST_SEGMENT_DOMAIN', 'Market segment is a known value', 'Validity', 'MEDIUM', 'Sales ops', 'DIM_CUSTOMER', 'C_MKTSEGMENT',
  'ACCEPTED_VALUES', 'C_MKTSEGMENT IN (''AUTOMOBILE'',''BUILDING'',''FURNITURE'',''HOUSEHOLD'',''MACHINERY'')',
  'Unknown segments fall out of segment-level sales dashboards.'),
 ('ORD_STATUS_DOMAIN',   'Order status is F, O or P',       'Validity', 'HIGH',   'Order management', 'FACT_ORDERS', 'O_ORDERSTATUS',
  'ACCEPTED_VALUES', 'O_ORDERSTATUS IN (''F'',''O'',''P'')',
  'Orders with an unknown status are skipped by fulfilment and billing.');

-- PATTERN checks (regex). The framework generates the DMF for you.
-- REGEXP_LIKE must match the WHOLE value, so '[0-9]{2}-[0-9]{3}-[0-9]{3}-[0-9]{4}' accepts
-- 25-989-741-2988 and rejects 259897412988, +25-989-741-2988 and 25-989-741-XXXX.
-- [0-9] is used instead of \d to avoid backslash escaping inside SQL strings.
INSERT INTO DMF_DEMO_DB.DQ.DQ_RULES (RULE_ID, RULE_NAME, DQ_DIMENSION, SEVERITY, OWNER, TABLE_NAME, COLUMN_NAMES,
                         CHECK_TYPE, RULE_ARG, BUSINESS_IMPACT) VALUES
 ('CUST_PHONE_FORMAT', 'Customer phone matches NN-NNN-NNN-NNNN', 'Validity', 'HIGH', 'CRM team', 'DIM_CUSTOMER', 'C_PHONE',
  'PATTERN', '[0-9]{2}-[0-9]{3}-[0-9]{3}-[0-9]{4}',
  'Malformed numbers fail the dialler and SMS gateway.');

-- REFERENTIAL INTEGRITY: fact -> dimension, header -> detail, and a COMPOUND key.
-- Snowflake does not enforce foreign keys, so without these checks orphan rows load silently and then
-- disappear from every report that uses an inner join. COLUMN_NAMES are the child's key columns,
-- REF_TABLE / REF_COLUMNS the parent's, in the same order. LI_PARTSUPP_FK uses two columns: each key
-- can be valid on its own while the PAIR is not (a real part from a real supplier with no contract).
INSERT INTO DMF_DEMO_DB.DQ.DQ_RULES (RULE_ID, RULE_NAME, DQ_DIMENSION, SEVERITY, OWNER, TABLE_NAME, COLUMN_NAMES,
                         CHECK_TYPE, REF_TABLE, REF_COLUMNS, BUSINESS_IMPACT) VALUES
 ('ORD_CUSTOMER_FK', 'Every order belongs to a known customer',      'Integrity', 'CRITICAL', 'Order management', 'FACT_ORDERS',   'O_CUSTKEY',
  'REFERENTIAL', 'DIM_CUSTOMER', 'C_CUSTKEY',
  'Orphan orders vanish from customer-level revenue (inner joins drop them).'),
 ('LI_ORDER_FK',     'Every order line has an order header',         'Integrity', 'CRITICAL', 'Order management', 'FACT_LINEITEM', 'L_ORDERKEY',
  'REFERENTIAL', 'FACT_ORDERS', 'O_ORDERKEY',
  'Lines without a header are shipped but never invoiced.'),
 ('LI_PART_FK',      'Every order line references a known part',     'Integrity', 'HIGH',     'Product data',     'FACT_LINEITEM', 'L_PARTKEY',
  'REFERENTIAL', 'DIM_PART', 'P_PARTKEY',
  'Unknown parts break margin and inventory reporting.'),
 ('LI_SUPPLIER_FK',  'Every order line references a known supplier', 'Integrity', 'HIGH',     'Procurement',      'FACT_LINEITEM', 'L_SUPPKEY',
  'REFERENTIAL', 'DIM_SUPPLIER', 'S_SUPPKEY',
  'Unknown suppliers cannot be paid or audited.'),
 ('LI_PARTSUPP_FK',  'Part is bought from a contracted supplier',    'Integrity', 'HIGH',     'Procurement',      'FACT_LINEITEM', 'L_PARTKEY, L_SUPPKEY',
  'REFERENTIAL', 'DIM_PARTSUPP', 'PS_PARTKEY, PS_SUPPKEY',
  'Off-contract buying: both keys are valid on their own, only the combination is wrong.'),
 ('CUST_NATION_FK',  'Customer nation exists',                       'Integrity', 'MEDIUM',   'Customer MDM',     'DIM_CUSTOMER',  'C_NATIONKEY',
  'REFERENTIAL', 'DIM_NATION', 'N_NATIONKEY',
  'Customers with an unknown country drop out of regional reporting and tax.');

-- A hand-written CUSTOM DMF (two-column business rule, created in ACT 2). COLUMN_NAMES are passed to
-- the DMF in this order, matching its TABLE(SHIP_DATE, RECEIPT_DATE) signature.
INSERT INTO DMF_DEMO_DB.DQ.DQ_RULES (RULE_ID, RULE_NAME, DQ_DIMENSION, SEVERITY, OWNER, TABLE_NAME, COLUMN_NAMES,
                         CHECK_TYPE, DMF_NAME, DRILLDOWN_FILTER, BUSINESS_IMPACT) VALUES
 ('LI_RECEIPT_AFTER_SHIP', 'Goods are received on or after ship date', 'Consistency', 'MEDIUM', 'Logistics', 'FACT_LINEITEM',
  'L_SHIPDATE, L_RECEIPTDATE', 'CUSTOM', 'DQ_RECEIPT_BEFORE_SHIP', 'L_RECEIPTDATE < L_SHIPDATE',
  'Impossible dates corrupt delivery lead-time KPIs and carrier SLAs.');

-- GUARD: RULE_ID must be unique (it is the expectation name and the key every procedure uses), but
-- Snowflake does not enforce primary keys. This must return ZERO rows.
SELECT RULE_ID, COUNT(*) AS N FROM DMF_DEMO_DB.DQ.DQ_RULES GROUP BY RULE_ID HAVING COUNT(*) > 1;

-- SHOW ON SCREEN: this is the entire data quality configuration.
SELECT RULE_ID, RULE_NAME, DQ_DIMENSION, SEVERITY, OWNER, TABLE_NAME, COLUMN_NAMES, CHECK_TYPE, EXPECTATION
FROM DMF_DEMO_DB.DQ.DQ_RULES ORDER BY DQ_DIMENSION, TABLE_NAME, RULE_ID;


/* =====================================================================================
   ACT 6: SYNC: SNOWFLAKE ATTACHES EVERY RULE
   WHY      Turns the 19 rows into real Snowflake objects: each table gets its DMFs, expectations and
            schedule. From here on the checks belong to the platform, not to our scripts.
   WHAT     SYNC reads the 19 pending rules, sets a schedule on each of the 4 tables that carry rules
            (DIM_CUSTOMER, FACT_ORDERS, FACT_LINEITEM, STG_VENDOR_FEED; the other dimensions are only
            referenced as parents), generates the
            pattern DMF for CUST_PHONE_FORMAT, and runs 19 ALTER TABLE ... ADD DATA METRIC FUNCTION
            statements. Then we ask Snowflake (not our own flags) what is attached.
   EXPECT   "Attached: 19. Detached: 0. Errors: none". The flag query shows APPLIED_FLAG = 'Y' and an
            empty LAST_ERROR for all 19. The reference query lists 5 DMFs on FACT_LINEITEM.
   IF NOT   Read LAST_ERROR. Typical causes: missing grants (ACT 0), Standard edition, or a DMF name
            Snowflake doesn't recognise. Fix the row and call SYNC again: it only retries pending rules.
   ===================================================================================== */
CALL DMF_DEMO_DB.DQ.SYNC_DQ_RULES();          -- expect "Attached: 19. Detached: 0. Errors: none". A second call attaches 0.

-- If anything failed, the reason is stored on the rule:
SELECT RULE_ID, APPLIED_FLAG, RESOLVED_DMF, LAST_ERROR FROM DMF_DEMO_DB.DQ.DQ_RULES ORDER BY APPLIED_FLAG, RULE_ID;

-- SHOW ON SCREEN: Snowflake itself now owns these checks. Not our scripts: the platform's metadata.
-- 1) Which DMFs are attached to the biggest table, with their arguments and schedule:
SELECT *
FROM TABLE(DMF_DEMO_DB.INFORMATION_SCHEMA.DATA_METRIC_FUNCTION_REFERENCES(
  REF_ENTITY_NAME => 'DMF_DEMO_DB.SALES.FACT_LINEITEM', REF_ENTITY_DOMAIN => 'TABLE'));

-- 2) The pass/fail expectations Snowflake stored for them (named after our RULE_IDs):
SELECT * FROM TABLE(DMF_DEMO_DB.INFORMATION_SCHEMA.DATA_METRIC_FUNCTION_EXPECTATIONS(
  REF_ENTITY_NAME => 'DMF_DEMO_DB.SALES.FACT_LINEITEM', REF_ENTITY_DOMAIN => 'TABLE'));

-- Then in Snowsight: Catalog > Database Explorer > DMF_DEMO_DB > SALES > FACT_LINEITEM > "Data Quality" tab,
-- and Governance & security > Data quality for the account-wide dashboard.


/* =====================================================================================
   ACT 7: BASELINE RUN: EVERYTHING GREEN
   WHY      Proves the rules are correct on good data: a check that fires on clean data is noise.
            It also gives the trend view its first point (100%).
   WHAT     RUN_DQ_CHECKS asks Snowflake to evaluate all 19 expectations now and stores the results.
   EXPECT   "Rules: 19 | Pass: 19 | Issues: 0 | Errors: 0" (takes up to a minute: the integrity checks
            scan 6M order lines). Scorecard 100% for every table and every dimension.
   IF NOT   Look at VW_DQ_LATEST for ERROR rows and their ERROR_MESSAGE.
   ===================================================================================== */
CALL DMF_DEMO_DB.DQ.RUN_DQ_CHECKS('BASELINE');   -- expect Rules: 19 | Pass: 19 | Issues: 0 | Errors: 0

SELECT * FROM DMF_DEMO_DB.DQ.VW_DQ_SCORECARD ORDER BY RULES DESC;    -- 100% everywhere
SELECT * FROM DMF_DEMO_DB.DQ.VW_DQ_BY_DIMENSION ORDER BY DQ_DIMENSION;


/* =====================================================================================
   ACT 8: "A BAD LOAD JUST ARRIVED". PLANT 16 DEFECTS.
   WHY      To show detection we need defects whose exact size we know in advance. In real life
            these arrive from upstream systems; here we create them on purpose, one per rule.
   HOW      Rows are picked with MOD() on the keys, which gives exact counts because TPC-H keys are
            consecutive (customers 1..150,000, parts 1..200,000):
              MOD(C_CUSTKEY, 600) = 1   -> keys 1, 601, 1201, ... -> 150,000 / 600 = 250 rows
              MOD(C_CUSTKEY, 500) = 2   -> 150,000 / 500  = 300 rows
              MOD(C_CUSTKEY, 750) = 3   -> 150,000 / 750  = 200 rows
              MOD(C_CUSTKEY, 1000) = 4  -> 150,000 / 1000 = 150 rows
              MOD(C_CUSTKEY, 15000) = 8 -> 150,000 / 15000 = 10 rows
              MOD(C_CUSTKEY, 1500) = 6  -> 150,000 / 1500 = 100 rows
              MOD(C_CUSTKEY, 3000) = 5  -> 150,000 / 3000 = 50 rows
              MOD(P_PARTKEY, 5000) = 9  -> 200,000 / 5000 = 40 rows
            The remainders are chosen so the sets never share a row where it would matter (a phone
            set to NULL by D01 is never also reformatted by D02). Orders are picked with
            ORDER BY ... LIMIT n OFFSET m, at different offsets, for the same reason.
            New rows (D08, D11-D13) use key ranges far above TPC-H's (orders 900,000,000+, customers
            9,000,000+, order lines 800,000,000+, parts 90,000,000+) so they can never collide with real keys.
   EXPECT   Each statement reports its row count: they should match the numbers in the comments.
            Then the ledger INSERT records 20 rows: 17 planted defects plus 3 controls.
   NOTE     Nothing is re-checked yet. Changing data does not change any status until the checks
            run again (ACT 9), or Snowflake's schedule fires (the vendor feed uses TRIGGER_ON_CHANGES,
            so Snowflake re-checks it by itself within minutes: look at its Data Quality tab).
   ===================================================================================== */

-- D01 Completeness: 250 customers lose their phone number
UPDATE DMF_DEMO_DB.SALES.DIM_CUSTOMER SET C_PHONE = NULL WHERE MOD(C_CUSTKEY, 600) = 1;

-- D02 Pattern: 300 phones malformed three different ways
UPDATE DMF_DEMO_DB.SALES.DIM_CUSTOMER
SET C_PHONE = CASE MOD(C_CUSTKEY, 3)
                WHEN 0 THEN REPLACE(C_PHONE, '-', '')              -- 259897412988   (dashes stripped)
                WHEN 1 THEN '+' || C_PHONE                         -- +25-989-741-2988 (extra prefix)
                ELSE SUBSTR(C_PHONE, 1, 11) || 'XXXX' END          -- 25-989-741-XXXX  (letters)
WHERE MOD(C_CUSTKEY, 500) = 2;

-- D03 Format validity: 200 emails with no @
UPDATE DMF_DEMO_DB.SALES.DIM_CUSTOMER
SET C_EMAIL = IFF(MOD(C_CUSTKEY, 2) = 0, REPLACE(C_EMAIL, '@', '.'), REPLACE(C_EMAIL, '@', ' at '))
WHERE MOD(C_CUSTKEY, 750) = 3;

-- D04 Domain: 150 segments outside the list ('RETAIL', and lowercase values: the check is case-sensitive)
UPDATE DMF_DEMO_DB.SALES.DIM_CUSTOMER
SET C_MKTSEGMENT = IFF(MOD(C_CUSTKEY, 2) = 0, 'RETAIL', LOWER(C_MKTSEGMENT))
WHERE MOD(C_CUSTKEY, 1000) = 4;

-- D05 Integrity: 10 customers point to nation 99, which does not exist
UPDATE DMF_DEMO_DB.SALES.DIM_CUSTOMER SET C_NATIONKEY = 99 WHERE MOD(C_CUSTKEY, 15000) = 8;

-- D06 Tolerance: 100 addresses blanked = 0.07%, inside the 1% threshold, so this must still PASS
UPDATE DMF_DEMO_DB.SALES.DIM_CUSTOMER SET C_ADDRESS = NULL WHERE MOD(C_CUSTKEY, 1500) = 6;

-- D07 Uniqueness: 50 customers loaded twice (clean copies, so they trip only the uniqueness rule).
--     Remainder 5 is outside every set above, so the copies carry no other defect.
INSERT INTO DMF_DEMO_DB.SALES.DIM_CUSTOMER
SELECT * FROM DMF_DEMO_DB.SALES.DIM_CUSTOMER WHERE MOD(C_CUSTKEY, 3000) = 5;

-- D08 Fact -> dimension: 120 orders for customers that don't exist (new, unique order keys).
--     Copies of the first 120 orders, with order key + 900,000,000 and customer keys 9,000,001+.
INSERT INTO DMF_DEMO_DB.SALES.FACT_ORDERS
  (O_ORDERKEY, O_CUSTKEY, O_ORDERSTATUS, O_TOTALPRICE, O_ORDERDATE, O_ORDERPRIORITY, LOAD_TS)
SELECT O_ORDERKEY + 900000000, 9000000 + ROW_NUMBER() OVER (ORDER BY O_ORDERKEY),
       O_ORDERSTATUS, O_TOTALPRICE, O_ORDERDATE, O_ORDERPRIORITY, CURRENT_TIMESTAMP()
FROM DMF_DEMO_DB.SALES.FACT_ORDERS
ORDER BY O_ORDERKEY LIMIT 120;

-- D09 Validity: 15 orders with a negative total (the 1,001st to 1,015th real orders).
--     O_ORDERKEY < 900000000 excludes the D08 copies.
UPDATE DMF_DEMO_DB.SALES.FACT_ORDERS SET O_TOTALPRICE = -O_TOTALPRICE
WHERE O_ORDERKEY IN (SELECT O_ORDERKEY FROM DMF_DEMO_DB.SALES.FACT_ORDERS
                     WHERE O_ORDERKEY < 900000000 ORDER BY O_ORDERKEY LIMIT 15 OFFSET 1000);

-- D10 Domain: 25 orders with status 'X'
UPDATE DMF_DEMO_DB.SALES.FACT_ORDERS SET O_ORDERSTATUS = 'X'
WHERE O_ORDERKEY IN (SELECT O_ORDERKEY FROM DMF_DEMO_DB.SALES.FACT_ORDERS
                     WHERE O_ORDERKEY < 900000000 ORDER BY O_ORDERKEY LIMIT 25 OFFSET 2000);

-- D11 Header -> detail: 60 order lines whose order header doesn't exist.
--     Copies of the first line of the first 60 orders, moved to order keys 800,000,001+ (no such
--     order) and line number 8 (TPC-H never goes above 7). Parts and suppliers stay valid.
INSERT INTO DMF_DEMO_DB.SALES.FACT_LINEITEM
  (L_ORDERKEY, L_LINENUMBER, L_PARTKEY, L_SUPPKEY, L_QUANTITY, L_EXTENDEDPRICE, L_SHIPDATE, L_RECEIPTDATE, L_SHIPMODE, LOAD_TS)
SELECT 800000000 + ROW_NUMBER() OVER (ORDER BY L_ORDERKEY), 8, L_PARTKEY, L_SUPPKEY, L_QUANTITY, L_EXTENDEDPRICE,
       L_SHIPDATE, L_RECEIPTDATE, L_SHIPMODE, CURRENT_TIMESTAMP()
FROM DMF_DEMO_DB.SALES.FACT_LINEITEM
WHERE L_LINENUMBER = 1
ORDER BY L_ORDERKEY LIMIT 60;

-- D12 Fact -> dimension: 75 lines for parts that don't exist (these ALSO break the compound key rule,
--     because a part that doesn't exist can't have a supplier contract). Real orders, line number 9,
--     part keys 90,000,001+.
INSERT INTO DMF_DEMO_DB.SALES.FACT_LINEITEM
  (L_ORDERKEY, L_LINENUMBER, L_PARTKEY, L_SUPPKEY, L_QUANTITY, L_EXTENDEDPRICE, L_SHIPDATE, L_RECEIPTDATE, L_SHIPMODE, LOAD_TS)
SELECT L_ORDERKEY, 9, 90000000 + ROW_NUMBER() OVER (ORDER BY L_ORDERKEY), L_SUPPKEY, L_QUANTITY, L_EXTENDEDPRICE,
       L_SHIPDATE, L_RECEIPTDATE, L_SHIPMODE, CURRENT_TIMESTAMP()
FROM DMF_DEMO_DB.SALES.FACT_LINEITEM
WHERE L_LINENUMBER = 1 AND L_ORDERKEY < 800000000
ORDER BY L_ORDERKEY LIMIT 75;

-- D13 Compound key: 40 lines buy a REAL part from a REAL supplier, but that supplier has no contract
--     for that part. Single-column checks stay green; only the compound-key rule sees it.
--     bad_pairs: for each part, compute a supplier key 1..10,000 from a formula and keep the first 40
--                parts where that (part, supplier) pair is NOT in DIM_PARTSUPP.
--     template:  40 real order lines to copy the other columns from (line number 10).
--     Joining the two on RN (1..40) gives 40 new lines with real keys in an uncontracted pairing.
INSERT INTO DMF_DEMO_DB.SALES.FACT_LINEITEM
  (L_ORDERKEY, L_LINENUMBER, L_PARTKEY, L_SUPPKEY, L_QUANTITY, L_EXTENDEDPRICE, L_SHIPDATE, L_RECEIPTDATE, L_SHIPMODE, LOAD_TS)
WITH bad_pairs AS (
  SELECT p.P_PARTKEY, MOD(p.P_PARTKEY * 7 + 13, 10000) + 1 AS SUPPKEY,
         ROW_NUMBER() OVER (ORDER BY p.P_PARTKEY) AS RN
  FROM DMF_DEMO_DB.SALES.DIM_PART p
  WHERE NOT EXISTS (SELECT 1 FROM DMF_DEMO_DB.SALES.DIM_PARTSUPP ps
                    WHERE ps.PS_PARTKEY = p.P_PARTKEY
                      AND ps.PS_SUPPKEY = MOD(p.P_PARTKEY * 7 + 13, 10000) + 1)
  QUALIFY RN <= 40
), template AS (
  SELECT l.*, ROW_NUMBER() OVER (ORDER BY l.L_ORDERKEY) AS RN
  FROM DMF_DEMO_DB.SALES.FACT_LINEITEM l
  WHERE l.L_LINENUMBER = 1 AND l.L_ORDERKEY < 800000000
  QUALIFY RN <= 40
)
SELECT t.L_ORDERKEY, 10, b.P_PARTKEY, b.SUPPKEY, t.L_QUANTITY, t.L_EXTENDEDPRICE,
       t.L_SHIPDATE, t.L_RECEIPTDATE, t.L_SHIPMODE, CURRENT_TIMESTAMP()
FROM template t JOIN bad_pairs b ON b.RN = t.RN;

-- D14 Consistency: 35 lines "received" 5 days before they shipped. Line 1 of 35 real orders
--     (every order has exactly one line 1, so exactly 35 rows change). TPC-H always receives after
--     shipping, so the baseline for this rule is 0.
UPDATE DMF_DEMO_DB.SALES.FACT_LINEITEM SET L_RECEIPTDATE = DATEADD(day, -5, L_SHIPDATE)
WHERE L_LINENUMBER = 1
  AND L_ORDERKEY IN (SELECT O_ORDERKEY FROM DMF_DEMO_DB.SALES.FACT_ORDERS
                     WHERE O_ORDERKEY < 900000000 ORDER BY O_ORDERKEY LIMIT 35 OFFSET 3000);

-- D15 Timeliness + volume: the vendor file is 3 days late AND only 1,200 of 5,000 rows arrived
DELETE FROM DMF_DEMO_DB.SALES.STG_VENDOR_FEED WHERE FEED_ID > 1200;
UPDATE DMF_DEMO_DB.SALES.STG_VENDOR_FEED SET LOAD_TS = DATEADD(day, -3, CURRENT_TIMESTAMP());

-- D16 Pattern (for ACT 10): 40 brands written 'Brand-13' instead of 'Brand#13'. No rule covers this YET.
UPDATE DMF_DEMO_DB.SALES.DIM_PART SET P_BRAND = REPLACE(P_BRAND, '#', '-') WHERE MOD(P_PARTKEY, 5000) = 9;

-- Record what we planted and what we expect. C01-C03 are CONTROLS: untouched rules that must stay green
-- (proves there are no false alarms). EXPECTED_METRIC NULL = only the PASS/ISSUE outcome is asserted:
--   D06  NULL_PERCENT returns a percentage (about 0.07), not a row count
--   D07  DUPLICATE_COUNT may count 50 (the extra copies) or 100 (every row in a duplicated pair)
--   D15 FEED_FRESHNESS  returns seconds (about 259,200 = 3 days), which depends on when you run it
--   C03  ROW_COUNT returns the full table size (about 1.5 million)
INSERT INTO DMF_DEMO_DB.DQ.DQ_DEFECT_LEDGER (SCENARIO_ID, RULE_ID, DEFECT_DESCRIPTION, ROWS_INJECTED, EXPECTED_METRIC, EXPECTED_STATUS) VALUES
 ('D01', 'CUST_PHONE_NOT_NULL',   '250 customers lost their phone number',                               250,  250,  'ISSUE'),
 ('D02', 'CUST_PHONE_FORMAT',     '300 phones malformed (no dashes, + prefix, letters)',                 300,  300,  'ISSUE'),
 ('D03', 'CUST_EMAIL_VALID',      '200 emails with no @',                                                200,  200,  'ISSUE'),
 ('D04', 'CUST_SEGMENT_DOMAIN',   '150 segments outside the allowed list (RETAIL, lowercase)',           150,  150,  'ISSUE'),
 ('D05', 'CUST_NATION_FK',        '10 customers point to nation 99',                                     10,   10,   'ISSUE'),
 ('D06', 'CUST_ADDRESS_NULL_PCT', '100 addresses blanked: 0.07%, inside the 1% tolerance',               100,  NULL, 'PASS'),
 ('D07', 'CUST_PK_UNIQUE',        '50 customers loaded twice',                                           50,   NULL, 'ISSUE'),
 ('D08', 'ORD_CUSTOMER_FK',       '120 orders for customers that do not exist',                          120,  120,  'ISSUE'),
 ('D09', 'ORD_NO_NEGATIVE_PRICE', '15 orders with a negative total',                                     15,   15,   'ISSUE'),
 ('D10', 'ORD_STATUS_DOMAIN',     '25 orders with status X',                                             25,   25,   'ISSUE'),
 ('D11', 'LI_ORDER_FK',           '60 order lines with no order header',                                 60,   60,   'ISSUE'),
 ('D12', 'LI_PART_FK',            '75 order lines for parts that do not exist',                          75,   75,   'ISSUE'),
 ('D13', 'LI_PARTSUPP_FK',        '40 lines bought off-contract (+75 from D12 = 115)',                   40,   115,  'ISSUE'),
 ('D14', 'LI_RECEIPT_AFTER_SHIP', '35 lines received before they shipped',                               35,   35,   'ISSUE'),
 ('D15', 'FEED_FRESHNESS',        'Vendor file is 3 days late',                                          NULL, NULL, 'ISSUE'),
 ('D15', 'FEED_VOLUME',           'Vendor file arrived with 1,200 of 5,000 rows',                        3800, 1200, 'ISSUE'),
 ('D16', 'PART_BRAND_FORMAT',     '40 brands written Brand-NN (rule is added in ACT 10)',                40,   40,   'ISSUE'),
 ('C01', 'LI_SUPPLIER_FK',        'Control: nothing planted, must stay PASS',                            0,    0,    'PASS'),
 ('C02', 'ORD_PK_UNIQUE',         'Control: nothing planted, must stay PASS',                            0,    0,    'PASS'),
 ('C03', 'ORD_VOLUME',            'Control: nothing planted, must stay PASS',                            0,    NULL, 'PASS');


/* =====================================================================================
   ACT 9: RUN AGAIN: THE PLATFORM CATCHES IT
   WHY      The heart of the demo: same rules, same procedure, different data, and every problem
            surfaces with a number, a severity, an owner and the rows to fix.
   WHAT     One run, then four views of the result: scorecard, alert inbox, drill-down, proof.
   EXPECT   "Rules: 19 | Pass: 4 | Issues: 15 | Errors: 0". Overall score 4/19 = 21.1%.
            The 4 passes are the three controls plus CUST_ADDRESS_NULL_PCT (defect within tolerance).
            Detection proof: MATCH on every row except D16 (NOT RUN YET until ACT 10).
   ===================================================================================== */
CALL DMF_DEMO_DB.DQ.RUN_DQ_CHECKS('AFTER_BAD_LOAD');   -- expect Rules: 19 | Pass: 4 | Issues: 15 | Errors: 0

-- 1. The headline: score per table, critical issues called out
SELECT * FROM DMF_DEMO_DB.DQ.VW_DQ_SCORECARD ORDER BY CRITICAL_ISSUES DESC, ISSUES DESC;
SELECT * FROM DMF_DEMO_DB.DQ.VW_DQ_BY_DIMENSION ORDER BY DQ_SCORE_PCT;

-- 2. The inbox: what broke, how badly, and why the business should care
SELECT * FROM DMF_DEMO_DB.DQ.VW_DQ_OPEN_ALERTS
ORDER BY DECODE(SEVERITY, 'CRITICAL', 1, 'HIGH', 2, 'MEDIUM', 3, 4), TABLE_NAME;

-- 3. Drill-down: from a number to the exact rows a steward must fix
CALL DMF_DEMO_DB.DQ.DQ_FAILED_ROWS('ORD_CUSTOMER_FK');      -- the 120 orphan orders (fact -> dimension)
CALL DMF_DEMO_DB.DQ.DQ_FAILED_ROWS('LI_PARTSUPP_FK');       -- the 115 off-contract lines (compound key)
CALL DMF_DEMO_DB.DQ.DQ_FAILED_ROWS('CUST_PHONE_FORMAT');    -- the 300 malformed phones (pattern)
CALL DMF_DEMO_DB.DQ.DQ_FAILED_ROWS('CUST_SEGMENT_DOMAIN');  -- via Snowflake's SYSTEM$DATA_METRIC_SCAN
CALL DMF_DEMO_DB.DQ.DQ_FAILED_ROWS_SQL('LI_PARTSUPP_FK');   -- shows the SQL it generated (transparency)

-- 4. The proof: every planted defect caught with the exact count, and the controls stayed green.
--    Expect VERDICT = MATCH on every row except D16 ("NOT RUN YET" until ACT 10).
SELECT * FROM DMF_DEMO_DB.DQ.VW_DQ_DETECTION_PROOF ORDER BY SCENARIO_ID, RULE_ID;


/* =====================================================================================
   ACT 10: "NEW REQUIREMENT FROM THE BUSINESS": ADD A RULE WITH ONE INSERT
   WHY      Shows the cost of change: a new rule is one row, live in seconds, with no code release.
   WHAT     Product data says brands must look like Brand#NN. We INSERT a PATTERN rule; SYNC generates
            its DMF and attaches it; RUN measures all 20 rules. The 40 bad brands planted in ACT 8 (D16)
            are found immediately, even though they were loaded BEFORE the rule existed.
   EXPECT   SYNC: "Attached: 1". RUN: "Rules: 20 | Pass: 4 | Issues: 16 | Errors: 0".
            DQ_FAILED_ROWS lists 40 parts with brands like Brand-13. Proof row D16: MATCH.
   ===================================================================================== */
INSERT INTO DMF_DEMO_DB.DQ.DQ_RULES (RULE_ID, RULE_NAME, DQ_DIMENSION, SEVERITY, OWNER, TABLE_NAME, COLUMN_NAMES,
                         CHECK_TYPE, RULE_ARG, BUSINESS_IMPACT)
VALUES ('PART_BRAND_FORMAT', 'Part brand matches Brand#NN', 'Validity', 'MEDIUM', 'Product data', 'DIM_PART', 'P_BRAND',
        'PATTERN', 'Brand#[1-5][1-5]', 'Malformed brands break brand-level margin reporting.');

CALL DMF_DEMO_DB.DQ.SYNC_DQ_RULES();                 -- Attached: 1 (it generated DQ_PATTERN_PART_BRAND_FORMAT and attached it)
CALL DMF_DEMO_DB.DQ.RUN_DQ_CHECKS('NEW_RULE');       -- 20 rules now
CALL DMF_DEMO_DB.DQ.DQ_FAILED_ROWS('PART_BRAND_FORMAT');                                   -- the 40 bad brands
SELECT * FROM DMF_DEMO_DB.DQ.VW_DQ_DETECTION_PROOF WHERE SCENARIO_ID = 'D16';             -- MATCH

-- Switching a rule off is also just data (optional): SYNC detaches it from the table.
-- UPDATE DQ.DQ_RULES SET ACTIVE_FLAG = 'N' WHERE RULE_ID = 'ORD_VOLUME';
-- CALL DQ.SYNC_DQ_RULES();              -- Detached: 1
-- UPDATE DQ.DQ_RULES SET ACTIVE_FLAG = 'Y' WHERE RULE_ID = 'ORD_VOLUME';
-- CALL DQ.SYNC_DQ_RULES();              -- Attached: 1
-- To change a PATTERN regex: set ACTIVE_FLAG 'N', SYNC, edit RULE_ARG, set 'Y', SYNC.


/* =====================================================================================
   ACT 11: REMEDIATE AND PROVE RECOVERY
   WHY      Detection is only useful if fixing is measurable. After the fix the same run must show
            100%, and the trend must show the dip and the recovery.
   WHAT     Two remediation patterns:
              QUARANTINE  rows that break integrity are copied to QUARANTINE_* tables (kept for
                          investigation, with the rule and time) and then removed from the fact.
              RESTORE     corrupted values are put back from the source system of record (TPC-H).
            INSERT OVERWRITE replaces a table's rows but keeps the table itself, and therefore its
            DMF associations. CREATE OR REPLACE would create a new table and drop them.
            Order matters: orders are quarantined before lines, so "line without a header" is judged
            against the cleaned orders table.
   EXPECT   Quarantine counts 120 orders and 175 lines (60 + 75 + 40).
            RUN: "Rules: 20 | Pass: 20 | Issues: 0 | Errors: 0". Trend: 100 -> 21.1 -> 20 -> 100.
   ===================================================================================== */

-- Quarantine orphan orders, then remove them from the fact
CREATE OR REPLACE TABLE DMF_DEMO_DB.SALES.QUARANTINE_ORDERS AS
SELECT o.*, 'ORD_CUSTOMER_FK' AS DQ_RULE_ID, CURRENT_TIMESTAMP() AS QUARANTINED_AT
FROM DMF_DEMO_DB.SALES.FACT_ORDERS o
WHERE NOT EXISTS (SELECT 1 FROM DMF_DEMO_DB.SALES.DIM_CUSTOMER c WHERE c.C_CUSTKEY = o.O_CUSTKEY);

DELETE FROM DMF_DEMO_DB.SALES.FACT_ORDERS o
USING DMF_DEMO_DB.SALES.QUARANTINE_ORDERS q
WHERE o.O_ORDERKEY = q.O_ORDERKEY;

-- Quarantine order lines that break any integrity rule (no header, or no part/supplier contract)
CREATE OR REPLACE TABLE DMF_DEMO_DB.SALES.QUARANTINE_LINEITEM AS
SELECT l.*, CURRENT_TIMESTAMP() AS QUARANTINED_AT
FROM DMF_DEMO_DB.SALES.FACT_LINEITEM l
WHERE NOT EXISTS (SELECT 1 FROM DMF_DEMO_DB.SALES.FACT_ORDERS o WHERE o.O_ORDERKEY = l.L_ORDERKEY)
   OR NOT EXISTS (SELECT 1 FROM DMF_DEMO_DB.SALES.DIM_PARTSUPP ps
                  WHERE ps.PS_PARTKEY = l.L_PARTKEY AND ps.PS_SUPPKEY = l.L_SUPPKEY);

DELETE FROM DMF_DEMO_DB.SALES.FACT_LINEITEM l
USING DMF_DEMO_DB.SALES.QUARANTINE_LINEITEM q
WHERE l.L_ORDERKEY = q.L_ORDERKEY AND l.L_LINENUMBER = q.L_LINENUMBER AND l.L_PARTKEY = q.L_PARTKEY;

-- Restore corrupted values from the source system of record
UPDATE DMF_DEMO_DB.SALES.FACT_ORDERS o
SET O_ORDERSTATUS = s.O_ORDERSTATUS, O_TOTALPRICE = s.O_TOTALPRICE
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.ORDERS s
WHERE s.O_ORDERKEY = o.O_ORDERKEY
  AND (o.O_ORDERSTATUS <> s.O_ORDERSTATUS OR o.O_TOTALPRICE <> s.O_TOTALPRICE);

UPDATE DMF_DEMO_DB.SALES.FACT_LINEITEM l
SET L_RECEIPTDATE = s.L_RECEIPTDATE
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.LINEITEM s
WHERE s.L_ORDERKEY = l.L_ORDERKEY AND s.L_LINENUMBER = l.L_LINENUMBER
  AND l.L_RECEIPTDATE < l.L_SHIPDATE;

UPDATE DMF_DEMO_DB.SALES.DIM_PART p
SET P_BRAND = s.P_BRAND
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.PART s
WHERE s.P_PARTKEY = p.P_PARTKEY AND p.P_BRAND <> s.P_BRAND;

-- Customers: reload from source (fixes phones, emails, segments, nations, addresses AND removes duplicates)
INSERT OVERWRITE INTO DMF_DEMO_DB.SALES.DIM_CUSTOMER
SELECT C_CUSTKEY, C_NAME, C_ADDRESS, C_NATIONKEY, C_PHONE, C_ACCTBAL, C_MKTSEGMENT,
       LOWER(REPLACE(C_NAME, '#', '.')) || '@example.com', CURRENT_TIMESTAMP()
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.CUSTOMER;

-- Vendor feed: the complete file arrives (this also fires the feed's TRIGGER_ON_CHANGES schedule)
INSERT OVERWRITE INTO DMF_DEMO_DB.SALES.STG_VENDOR_FEED
SELECT ROW_NUMBER() OVER (ORDER BY PS_PARTKEY, PS_SUPPKEY), PS_PARTKEY, PS_SUPPKEY, PS_AVAILQTY, CURRENT_TIMESTAMP()
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.PARTSUPP
ORDER BY PS_PARTKEY, PS_SUPPKEY
LIMIT 5000;

CALL DMF_DEMO_DB.DQ.RUN_DQ_CHECKS('AFTER_FIX');      -- expect Rules: 20 | Pass: 20 | Issues: 0 | Errors: 0

SELECT * FROM DMF_DEMO_DB.DQ.VW_DQ_SCORECARD ORDER BY RULES DESC;                   -- back to 100%
SELECT * FROM DMF_DEMO_DB.DQ.VW_DQ_TREND ORDER BY STARTED_AT;                       -- 100 -> 21.1 -> 20 -> 100
SELECT COUNT(*) AS QUARANTINED_ORDERS FROM DMF_DEMO_DB.SALES.QUARANTINE_ORDERS;       -- 120
SELECT COUNT(*) AS QUARANTINED_LINES  FROM DMF_DEMO_DB.SALES.QUARANTINE_LINEITEM;     -- 175


/* =====================================================================================
   ACT 12: HOW THIS RUNS IN PRODUCTION (talk track + optional statements)
   WHY      The usual next question is "who presses the button?". Answer: nobody. Snowflake schedules
            the checks, a task refreshes the scorecard, and alerts reach people by email or Slack.
   WHAT     (a) runs now; (b) to (e) are commented out because they create account-level or
            always-on objects. Uncomment only if you want them.
   EXPECT   (a) returns the history of Snowflake's OWN scheduled runs on the vendor feed. It can be
            empty if no scheduled run has happened yet (the feed's TRIGGER_ON_CHANGES schedule fires
            a few minutes after its data changes).
   NOTE     Anything created here inside DMF_DEMO_DB (task, alert) is removed by the cleanup script.
            The notification integration is account-level: the cleanup script drops it separately.
   ===================================================================================== */

-- a) Snowflake's own scheduler already runs every check on its table's schedule (DQ_TABLE_SCHEDULE),
--    on serverless compute, with no warehouse to manage. Native history per table:
SELECT * FROM TABLE(SNOWFLAKE.LOCAL.DATA_QUALITY_MONITORING_RESULTS(
  REF_ENTITY_NAME => 'DMF_DEMO_DB.SALES.STG_VENDOR_FEED', REF_ENTITY_DOMAIN => 'TABLE'));
SELECT * FROM TABLE(SNOWFLAKE.LOCAL.DATA_QUALITY_MONITORING_EXPECTATION_STATUS(
  REF_ENTITY_NAME => 'DMF_DEMO_DB.SALES.STG_VENDOR_FEED', REF_ENTITY_DOMAIN => 'TABLE'));

-- b) Our own run + scorecard on a schedule, with a Snowflake TASK:
-- CREATE OR REPLACE TASK DMF_DEMO_DB.DQ.DQ_DAILY_RUN
--   WAREHOUSE = <your_warehouse>
--   SCHEDULE  = 'USING CRON 30 6 * * * Asia/Kolkata'
-- AS CALL DMF_DEMO_DB.DQ.RUN_DQ_CHECKS('TASK');
-- ALTER TASK DMF_DEMO_DB.DQ.DQ_DAILY_RUN RESUME;

-- c) Email when a CRITICAL rule fails (recipients must be verified users in the account).
--    The alert re-fires on every check while the condition holds; acknowledge or fix to stop it.
-- USE ROLE ACCOUNTADMIN;                       -- account-level object; then GRANT USAGE to SYSADMIN
-- CREATE NOTIFICATION INTEGRATION DQ_EMAIL_INT TYPE = EMAIL ENABLED = TRUE
--   ALLOWED_RECIPIENTS = ('you@company.com');
-- GRANT USAGE ON INTEGRATION DQ_EMAIL_INT TO ROLE SYSADMIN;
-- USE ROLE SYSADMIN;                            -- the alert lives in DMF_DEMO_DB, so SYSADMIN owns it
-- CREATE OR REPLACE ALERT DMF_DEMO_DB.DQ.DQ_CRITICAL_ALERT
--   WAREHOUSE = <your_warehouse>
--   SCHEDULE  = '60 MINUTE'
--   IF (EXISTS (SELECT 1 FROM DMF_DEMO_DB.DQ.VW_DQ_LATEST WHERE QUALITY_STATUS = 'ISSUE' AND SEVERITY = 'CRITICAL'))
--   THEN CALL SYSTEM$SEND_EMAIL('DQ_EMAIL_INT', 'you@company.com',
--          'Data quality: critical rule failing', 'Open DMF_DEMO_DB.DQ.VW_DQ_OPEN_ALERTS for details.');
-- ALTER ALERT DMF_DEMO_DB.DQ.DQ_CRITICAL_ALERT RESUME;
--    Snowflake can also send native data quality notifications (email or webhook to Slack/Teams) when an
--    expectation is violated, enabled at the database level. See "Sending notifications for data quality issues".

-- d) ML anomaly detection on volume and freshness: no thresholds to tune. It trains on history,
--    so it can't be shown live in a fresh demo. Example:
-- ALTER TABLE DMF_DEMO_DB.SALES.FACT_ORDERS
--   ADD DATA METRIC FUNCTION SNOWFLAKE.CORE.FRESHNESS ON (LOAD_TS) ANOMALY_DETECTION = TRUE;

-- e) Cost is visible per table (serverless DMF credits; this view can lag by a few hours):
-- SELECT * FROM SNOWFLAKE.ACCOUNT_USAGE.DATA_QUALITY_MONITORING_USAGE_HISTORY
-- ORDER BY START_TIME DESC LIMIT 50;

-- f) Snowsight UI for stewards with no SQL: Governance & security > Data quality (account dashboard),
--    and each table's "Data Quality" tab (checks, pass/fail history, failing records).

-- Finished? Run 99_cleanup.sql.
