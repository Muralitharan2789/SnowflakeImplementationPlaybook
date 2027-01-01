/* =====================================================================================
   LESSON 01: METADATA-DRIVEN DATA QUALITY WITH DATA METRIC FUNCTIONS (DMFs)
   Source: https://cloudyard.in/2026/11/stop-writing-data-quality-scripts-start-writing-metadata/
   Written from the article's design and run end to end in a Snowflake account. Adjust names to yours.

   THE PROBLEM
     Snowflake lets you attach a data quality check (a DMF) to a column, one ALTER TABLE at a time.
       ALTER TABLE CUSTOMER ADD DATA METRIC FUNCTION SNOWFLAKE.CORE.NULL_COUNT ON (C_PHONE);
     With 100 tables x 5 checks that is 500 statements to maintain by hand, with no central record
     of what exists, what ran, or what failed.

   THE IDEA
     Treat rules as DATA, not code. One row in a control table = one rule.

        DMF_METADATA (rules) --read by--> APPLY procedure --attaches DMFs to--> tables
              |
              +------------- read by--> RUN procedure   --writes--> DATA_QUALITY_AUDIT_LOG (every result)
                                                                    DATA_QUALITY_ALERTS    (violations only)

     To add a new rule you INSERT a row. The procedures never change.

   HOW TO USE THIS FILE
     Run it top to bottom, one section at a time, and read the comments before each statement.
     When finished, run 99_cleanup.sql to remove everything.
   ===================================================================================== */


/* -------------------------------------------------------------------------------------
   STEP 1: SANDBOX
   Create a separate database so nothing touches your real data, and so cleanup is one DROP.
   We copy 1000 rows from Snowflake's shared sample data into our own tables, because DMFs
   can only be attached to tables you own, not to the read-only shared sample tables.
   NOTE: needs the SNOWFLAKE_SAMPLE_DATA share (present in most accounts by default).
   ------------------------------------------------------------------------------------- */
CREATE DATABASE IF NOT EXISTS DMF_DB;
USE SCHEMA DMF_DB.PUBLIC;       -- everything below is created here (the procedures hardcode DMF_DB.PUBLIC)

CREATE OR REPLACE TABLE CUSTOMER AS
SELECT C_CUSTKEY, C_NAME, C_PHONE, C_MKTSEGMENT, C_ACCTBAL
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.CUSTOMER LIMIT 1000;

CREATE OR REPLACE TABLE ORDERS AS
SELECT O_ORDERKEY, O_CUSTKEY, O_TOTALPRICE
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.ORDERS LIMIT 1000;


/* -------------------------------------------------------------------------------------
   STEP 2: CUSTOM DMFs
   Snowflake ships built-in DMFs (SNOWFLAKE.CORE.NULL_COUNT, DUPLICATE_COUNT, ACCEPTED_VALUES...).
   For rules they don't cover you write your own.

   How to read a DMF definition:
     - T is a placeholder meaning "the table this DMF is attached to".
     - TABLE(C_ACCTBAL NUMBER) declares which column(s) the DMF receives as input.
     - It must RETURN a NUMBER: by convention the COUNT OF BAD ROWS. 0 = healthy, >0 = problem.
   Custom DMFs must exist BEFORE any rule in the control table refers to them.
   ------------------------------------------------------------------------------------- */
-- Flags customers whose account balance is above 9000 (a business rule we invented for practice).
CREATE OR REPLACE DATA METRIC FUNCTION CHECK_HIGH_ACCTBAL(T TABLE(C_ACCTBAL NUMBER))
RETURNS NUMBER AS $$ SELECT COUNT(*) FROM T WHERE C_ACCTBAL > 9000 $$;

-- Flags orders with a negative total price (should never happen).
CREATE OR REPLACE DATA METRIC FUNCTION CHECK_NEGATIVE_TOTALPRICE(T TABLE(O_TOTALPRICE NUMBER))
RETURNS NUMBER AS $$ SELECT COUNT(*) FROM T WHERE O_TOTALPRICE < 0 $$;


/* -------------------------------------------------------------------------------------
   STEP 3: THE CONTROL TABLE (the heart of the design)
   One row = one data quality rule. Column guide:

     RULE_NAME         Human-friendly name. Our procedures use it as the row key, so keep it UNIQUE.
     DATABASE_NAME     Database of the table to check. Defaults to DMF_DB.
     SCHEMA_NAME       Schema of the table to check. Defaults to PUBLIC. Set these two to monitor
                       tables elsewhere; the procedures build DATABASE.SCHEMA.TABLE from them.
                       (Custom DMFs are still referenced by bare name, so create them in the schema
                       you run the procedures from.)
     TABLE_NAME        Table to check.
     COLUMN_NAME       Column to check.
     DMF_NAME          Which function to run, e.g. NULL_COUNT.
     DMF_TYPE          'BUILT-IN' -> procedures add the SNOWFLAKE.CORE. prefix.
                       'CUSTOM'   -> used as-is (our own function from STEP 2).
     ACTIVE_FLAG       'Y' = rule is in use. Set to 'N' to switch it off without deleting it.
     DMF_SCHEDULE      Cron expression for Snowflake's own scheduler. It is set ONCE PER TABLE.
     DMF_APPLIED_FLAG  'N' = not attached yet, 'Y' = attached. Written by the APPLY procedure so a
                       rule is never attached twice.
     ATTACHED_AT       When it was attached.
     MEASUREMENT_TIME  Last time the RUN procedure measured this rule.
     DMF_ARGS          Extra argument text. Only ACCEPTED_VALUES needs it: a lambda such as
                       'col, col -> col IN (''A'',''B'')'. NULL for every other rule.
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE TABLE DMF_METADATA (
  RULE_NAME STRING,
  DATABASE_NAME STRING DEFAULT 'DMF_DB',       -- where the checked table lives (defaults keep the lesson inserts short)
  SCHEMA_NAME STRING DEFAULT 'PUBLIC',
  TABLE_NAME STRING, COLUMN_NAME STRING,
  DMF_NAME STRING, DMF_TYPE STRING,            -- 'BUILT-IN' | 'CUSTOM'
  ACTIVE_FLAG STRING DEFAULT 'Y',
  DMF_SCHEDULE STRING,
  DMF_APPLIED_FLAG STRING DEFAULT 'N', ATTACHED_AT TIMESTAMP,
  MEASUREMENT_TIME TIMESTAMP,
  DMF_ARGS STRING                              -- lambda text for ACCEPTED_VALUES
);

/* Register four rules. IMPORTANT: this only RECORDS INTENT. Nothing is attached or run yet.
   The cron 'USING CRON 0 1 1 1 * UTC' fires once a year (1 Jan, 01:00 UTC). The article uses it so
   Snowflake's own scheduler barely runs: we trigger checks manually (STEP 6), which keeps credit use
   predictable while learning. Real deployments would use e.g. a daily cron instead.
   Inside a SQL string, a single quote is written as two (''), hence the doubled quotes in DMF_ARGS. */
INSERT INTO DMF_METADATA (RULE_NAME, TABLE_NAME, COLUMN_NAME, DMF_NAME, DMF_TYPE, DMF_SCHEDULE, DMF_ARGS)
VALUES
 -- Rule 1: built-in. Counts NULLs in C_PHONE.
 ('Phone Nulls',        'CUSTOMER', 'C_PHONE',     'NULL_COUNT',               'BUILT-IN', 'USING CRON 0 1 1 1 * UTC', NULL),
 -- Rule 2: custom (STEP 2). Counts balances above 9000.
 ('High Acct Balance',  'CUSTOMER', 'C_ACCTBAL',   'CHECK_HIGH_ACCTBAL',       'CUSTOM',   'USING CRON 0 1 1 1 * UTC', NULL),
 -- Rule 3: custom (STEP 2). Counts negative order totals.
 ('Negative Price',     'ORDERS',   'O_TOTALPRICE','CHECK_NEGATIVE_TOTALPRICE','CUSTOM',   'USING CRON 0 1 1 1 * UTC', NULL),
 -- Rule 4: built-in with an argument. Counts rows whose segment is NOT in the allowed list.
 --         The text before '->' names the column(s); the text after is the condition.
 ('Valid Segment Code', 'CUSTOMER', 'C_MKTSEGMENT','ACCEPTED_VALUES',         'BUILT-IN', 'USING CRON 0 1 1 1 * UTC',
  'C_MKTSEGMENT, C_MKTSEGMENT -> C_MKTSEGMENT IN (''BUILDING'',''FURNITURE'',''AUTOMOBILE'',''HOUSEHOLD'',''MACHINERY'')');

-- Look at what you registered: DMF_APPLIED_FLAG should be 'N' for all rows.
SELECT RULE_NAME, TABLE_NAME, DMF_NAME, DMF_APPLIED_FLAG FROM DMF_METADATA;

-- GUARD: RULE_NAME must be unique (both procedures find rows by it) but Snowflake does not enforce
-- keys. This must return ZERO rows. If it returns any, rename or delete the duplicates before STEP 4.
SELECT RULE_NAME, COUNT(*) AS N FROM DMF_METADATA GROUP BY RULE_NAME HAVING COUNT(*) > 1;


/* -------------------------------------------------------------------------------------
   STEP 4: APPLY PROCEDURE: turns pending rules into real attached DMFs
   For every row with ACTIVE_FLAG='Y' and DMF_APPLIED_FLAG='N' it does:
     (a) validate the names (they get pasted into SQL text, so this blocks SQL injection)
     (b) set the table's schedule, ONCE per table (a table has only one schedule, shared by all its DMFs)
     (c) ALTER TABLE ... ADD DATA METRIC FUNCTION ... ON (...)   -> the real attach
     (d) flip DMF_APPLIED_FLAG to 'Y' so the next call skips it
   Errors are collected per rule and returned. (The article uses an empty catch block, which hides
   failures. Here a failed rule stays 'N' and is retried on the next call.)

   Procedure options: LANGUAGE JAVASCRIPT lets us loop over rows; EXECUTE AS CALLER runs with YOUR
   privileges, so you need the right to ALTER these tables.
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE PROCEDURE APPLY_PENDING_DMFS()
RETURNS STRING LANGUAGE JAVASCRIPT EXECUTE AS CALLER AS
$$
// Only letters, digits and underscores, not starting with a digit. Rejects anything like "x; DROP TABLE y".
const ID = /^[A-Za-z_][A-Za-z0-9_]*$/;
// Helper: run SQL, with optional bind values (?) so data values are never pasted into the text.
const q = (sql, binds) => snowflake.execute({sqlText: sql, binds: binds || []});

// Fetch every active rule that has not been attached yet.
const rs = q(`SELECT RULE_NAME, TABLE_NAME, COLUMN_NAME, DMF_NAME, DMF_TYPE, DMF_SCHEDULE, DMF_ARGS,
                     DATABASE_NAME, SCHEMA_NAME
              FROM DMF_METADATA WHERE ACTIVE_FLAG='Y' AND DMF_APPLIED_FLAG='N'`);
let ok = 0, errors = [];
const scheduled = new Set();   // remembers which tables already got their schedule in THIS run

while (rs.next()) {
  // Column positions 1..9 match the SELECT order above.
  const [rule, t, col, dmf, type, sched, args, db, sch] = [1,2,3,4,5,6,7,8,9].map(i => rs.getColumnValue(i));
  try {
    // (a) validate names before using them in SQL text
    if (![db, sch, t, col, dmf].every(v => ID.test(v))) throw new Error('bad identifier');
    const tbl = `${db}.${sch}.${t}`;   // fully qualified, so it works from any current schema
    // Built-in DMFs live in SNOWFLAKE.CORE; custom ones are in our own schema.
    const full = (type === 'BUILT-IN' ? 'SNOWFLAKE.CORE.' : '') + dmf;

    // (b) set the schedule once per table. If DMF_SCHEDULE is empty, fall back to the yearly cron.
    //     NOTE: this runs on every call for a table that still has pending rules, so it overwrites any
    //     schedule you changed by hand on that table. Keep schedules in DMF_SCHEDULE, not on the table.
    if (!scheduled.has(tbl)) {
      q(`ALTER TABLE ${tbl} SET DATA_METRIC_SCHEDULE = '${(sched || 'USING CRON 0 1 1 1 * UTC').replace(/'/g, "''")}'`);
      scheduled.add(tbl);
    }

    // (c) attach. ACCEPTED_VALUES takes a lambda as its argument, so we pass the stored DMF_ARGS text
    //     (e.g. "C_MKTSEGMENT, C_MKTSEGMENT -> C_MKTSEGMENT IN (...)"). Every other DMF just takes the column.
    const onCols = (dmf === 'ACCEPTED_VALUES' && args) ? args : col;
    q(`ALTER TABLE ${tbl} ADD DATA METRIC FUNCTION ${full} ON (${onCols})`);

    // (d) record success so this rule is not attached twice
    q(`UPDATE DMF_METADATA SET DMF_APPLIED_FLAG='Y', ATTACHED_AT=CURRENT_TIMESTAMP() WHERE RULE_NAME=?`, [rule]);
    ok++;
  } catch (e) { errors.push(rule + ': ' + e.message); }   // report the failure, then carry on with the next rule
}
return `Applied: ${ok}. Errors: ${errors.length ? errors.join(' | ') : 'none'}`;
$$;

-- Run it. Expect: "Applied: 4. Errors: none". Run it a second time: "Applied: 0" (nothing pending).
CALL APPLY_PENDING_DMFS();

-- VERIFY WITH SNOWFLAKE ITSELF, not just our flag. The flag says what WE believe;
-- this shows what Snowflake ACTUALLY has attached. You should see 3 DMFs on CUSTOMER.
SELECT * FROM TABLE(INFORMATION_SCHEMA.DATA_METRIC_FUNCTION_REFERENCES(
  REF_ENTITY_NAME => 'DMF_DB.PUBLIC.CUSTOMER', REF_ENTITY_DOMAIN => 'TABLE'));

-- Our flags should now be 'Y' with an ATTACHED_AT time.
SELECT RULE_NAME, DMF_APPLIED_FLAG, ATTACHED_AT FROM DMF_METADATA;


/* -------------------------------------------------------------------------------------
   STEP 5: RESULT TABLES
     DATA_QUALITY_AUDIT_LOG : one row for EVERY measurement -> history, trends, proof a check ran.
     DATA_QUALITY_ALERTS    : a row ONLY when a rule found problems (count > 0), with a readable
                              message -> the short list of things someone must act on.
   Keeping them separate means alerts stay readable while the audit log keeps the full record.
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE TABLE DATA_QUALITY_AUDIT_LOG (
  TABLE_NAME STRING, METRIC_NAME STRING, RULE_NAME STRING, METRIC_COUNT NUMBER, MEASUREMENT_TIME TIMESTAMP);
CREATE OR REPLACE TABLE DATA_QUALITY_ALERTS (
  TABLE_NAME STRING, METRIC_NAME STRING, RULE_NAME STRING, METRIC_COUNT NUMBER, MEASUREMENT_TIME TIMESTAMP,
  ALERT_MESSAGE STRING);


/* -------------------------------------------------------------------------------------
   STEP 6: RUN PROCEDURE: measure every active, attached rule on demand
   For each rule with ACTIVE_FLAG='Y' and DMF_APPLIED_FLAG='Y' it does:
     (a) build the query. A DMF can be CALLED DIRECTLY like a function, so no schedule has to fire:
            SELECT <dmf>(SELECT <column> FROM <table>)
         ACCEPTED_VALUES is the exception: it needs its lambda, so we use SYSTEM$DATA_METRIC_SCAN
         and pass the condition (the text after '->') as ARGUMENT_EXPRESSION.
     (b) read the single number returned (count of bad rows)
     (c) INSERT it into the AUDIT LOG (always)
     (d) if the number > 0, ALSO insert into ALERTS with a message
     (e) stamp MEASUREMENT_TIME on the rule's metadata row
   Each rule is wrapped in its own try/catch, so ONE broken rule does not stop the others.
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE PROCEDURE RUN_DMFS_MANUALLY()
RETURNS STRING LANGUAGE JAVASCRIPT EXECUTE AS CALLER AS
$$
const ID = /^[A-Za-z_][A-Za-z0-9_]*$/;     // same name check as the APPLY procedure
const q = (sql, binds) => snowflake.execute({sqlText: sql, binds: binds || []});

// Only rules that are switched on AND really attached.
const rs = q(`SELECT RULE_NAME, TABLE_NAME, COLUMN_NAME, DMF_NAME, DMF_TYPE, DMF_ARGS, DATABASE_NAME, SCHEMA_NAME
              FROM DMF_METADATA WHERE ACTIVE_FLAG='Y' AND DMF_APPLIED_FLAG='Y'`);
let total = 0, alerts = 0, errors = [];

while (rs.next()) {
  const [rule, tbl, col, dmf, type, args, db, sch] = [1,2,3,4,5,6,7,8].map(i => rs.getColumnValue(i));
  total++;
  try {
    if (![db, sch, tbl, col, dmf].every(v => ID.test(v))) throw new Error('bad identifier');
    const fq = `${db}.${sch}.${tbl}`;   // fully qualified table name; tbl stays the short name for logging
    const full = (type === 'BUILT-IN' ? 'SNOWFLAKE.CORE.' : '') + dmf;

    // (a) build the query
    let sql;
    if (dmf === 'ACCEPTED_VALUES') {
      // Take the condition after '->' and double any quotes so it is safe inside a SQL string.
      const expr = args.split('->')[1].trim().replace(/'/g, "''");
      sql = `SELECT COUNT(*) FROM TABLE(SYSTEM$DATA_METRIC_SCAN(REF_ENTITY_NAME => '${fq}',
             METRIC_NAME => 'SNOWFLAKE.CORE.ACCEPTED_VALUES', ARGUMENT_NAME => '${col}', ARGUMENT_EXPRESSION => '${expr}'))`;
    } else {
      // direct call, e.g. SELECT SNOWFLAKE.CORE.NULL_COUNT(SELECT C_PHONE FROM DMF_DB.PUBLIC.CUSTOMER)
      // The full table name means it works whatever schema the caller is currently in.
      sql = `SELECT ${full}(SELECT ${col} FROM ${fq})`;
    }

    // (b) run it and read the one number returned
    const r = q(sql); r.next();
    const n = r.getColumnValue(1);
    // A NULL result is an error, not a pass: (NULL > 0) is false and would silently skip the alert.
    if (n === null) throw new Error('DMF returned NULL');

    // (c) always log the measurement
    q(`INSERT INTO DATA_QUALITY_AUDIT_LOG VALUES (?,?,?,?,CURRENT_TIMESTAMP())`, [tbl, dmf, rule, n]);

    // (d) problems found -> also raise an alert
    if (n > 0) {
      alerts++;
      q(`INSERT INTO DATA_QUALITY_ALERTS VALUES (?,?,?,?,CURRENT_TIMESTAMP(),?)`,
        [tbl, dmf, rule, n, `Data quality issue: ${n} issue(s) for rule ${rule} on table ${tbl}`]);
    }

    // (e) remember when this rule was last measured
    q(`UPDATE DMF_METADATA SET MEASUREMENT_TIME=CURRENT_TIMESTAMP() WHERE RULE_NAME=?`, [rule]);
  } catch (e) { errors.push(rule + ': ' + e.message); }   // this rule failed; others still run
}
return `Rules: ${total} | Alerts: ${alerts} | Failed: ${errors.length} ${errors.join(' | ')}`;
$$;

-- Run it. Expect "Rules: 4 | Alerts: <some> | Failed: 0". Alert counts depend on the sample data.
CALL RUN_DMFS_MANUALLY();

-- Everything measured (one row per rule per run). Run the CALL again and watch this grow:
SELECT * FROM DATA_QUALITY_AUDIT_LOG ORDER BY MEASUREMENT_TIME DESC;
-- Only the rules that found problems, with the human-readable message:
SELECT * FROM DATA_QUALITY_ALERTS ORDER BY MEASUREMENT_TIME DESC;


/* -------------------------------------------------------------------------------------
   STEP 6B: LATEST-RESULT VIEW (current status per rule)
   The audit log keeps EVERY measurement, so after several runs it holds many rows per rule.
   For "what is the status NOW?" you only want the NEWEST row per rule. This view gives that:
     - QUALIFY ROW_NUMBER() OVER (PARTITION BY TABLE_NAME, RULE_NAME ORDER BY MEASUREMENT_TIME DESC) = 1
       keeps the most recent audit row for each (table, rule) pair.
     - We LEFT JOIN from DMF_METADATA so every ACTIVE rule appears, even one that has never run.
     - QUALITY_STATUS is the business meaning of the number:
         NOT_RUN = no measurement exists yet
         PASS    = latest count is 0
         ISSUE   = latest count is above 0
   Lesson 02 builds a semantic view on top of this so Claude can answer status questions.
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE VIEW VW_DQ_LATEST AS
SELECT
  m.TABLE_NAME,
  m.RULE_NAME,
  a.METRIC_COUNT,
  a.MEASUREMENT_TIME,
  CASE WHEN a.MEASUREMENT_TIME IS NULL THEN 'NOT_RUN'
       WHEN a.METRIC_COUNT = 0         THEN 'PASS'
       ELSE 'ISSUE' END AS QUALITY_STATUS
FROM DMF_METADATA m
LEFT JOIN (
  SELECT * FROM DATA_QUALITY_AUDIT_LOG
  QUALIFY ROW_NUMBER() OVER (PARTITION BY TABLE_NAME, RULE_NAME ORDER BY MEASUREMENT_TIME DESC) = 1
) a
  ON a.TABLE_NAME = m.TABLE_NAME AND a.RULE_NAME = m.RULE_NAME
WHERE m.ACTIVE_FLAG = 'Y';

-- One row per active rule. Run CALL RUN_DMFS_MANUALLY() again and the row count stays the same
-- (unlike the audit log, which grows), but MEASUREMENT_TIME moves forward.
SELECT * FROM VW_DQ_LATEST;


/* -------------------------------------------------------------------------------------
   STEP 7: THE PAYOFF: add a new rule with ONLY an INSERT
   Uncomment the statement below, then run the two CALLs. You wrote no new script and
   changed neither procedure. APPLY attaches just the new row; RUN measures all five rules.
   ------------------------------------------------------------------------------------- */
-- INSERT INTO DMF_METADATA (RULE_NAME, TABLE_NAME, COLUMN_NAME, DMF_NAME, DMF_TYPE, DMF_SCHEDULE)
-- VALUES ('Name Dupes', 'CUSTOMER', 'C_NAME', 'DUPLICATE_COUNT', 'BUILT-IN', 'USING CRON 0 1 1 1 * UTC');
-- CALL APPLY_PENDING_DMFS();
-- CALL RUN_DMFS_MANUALLY();

/* To switch a rule off without deleting it:  UPDATE DMF_METADATA SET ACTIVE_FLAG='N' WHERE RULE_NAME='...';
   RUN will skip it. (The DMF stays attached to the table until you detach it. See 99_cleanup.sql.)

   KNOWN LIMITATIONS
     - Procedures are called by hand. To automate, wrap the CALLs in a Snowflake TASK (stretch goal).
     - Table location comes from DATABASE_NAME / SCHEMA_NAME in DMF_METADATA (default DMF_DB.PUBLIC).
       Custom DMFs are still referenced by bare name, so create them in the schema you call from.
     - The audit log and VW_DQ_LATEST key on TABLE_NAME + RULE_NAME only (no database/schema), so two
       tables with the same name in different schemas need different RULE_NAMEs.
     - DMFs may need Enterprise edition or higher. If ALTER TABLE ... ADD DATA METRIC FUNCTION errors, check this.
     - Finished? Run 99_cleanup.sql. */
