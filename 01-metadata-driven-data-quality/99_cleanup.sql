/* =====================================================================================
   CLEANUP FOR 01_setup_and_run.sql
   Removes everything the demo created.
   Did you also build extension-claude-mcp? Run its 99_cleanup.sql FIRST: it has account-level objects.

   WHY RUN IT PROMPTLY
     Every monitored table in the demo has a DMF schedule (60 MINUTE, a nightly cron, or TRIGGER_ON_CHANGES).
     Those scheduled checks keep using serverless credits until the tables are gone.

   SAFE TO RUN AT ANY TIME
     After a full demo, after a partial one (stopped before ACT 10, or before ACT 6), twice in a row,
     or when the database doesn't exist at all. Every step either works or says it was skipped,
     and the DROP DATABASE at the end always runs.

   WHAT EACH OBJECT IS AND HOW IT GOES AWAY
     Object (created in)                                       Removed by
     ------------------------------------------------------    ---------------------------------
     DMF associations + expectations on 5 SALES tables (6,10)  step 1 (detach), then step 3
     Table DMF schedules (ACT 6)                               step 3 (dropped with the tables)
     Generated DMFs DQ_PATTERN_* (ACT 6, ACT 10)               step 1 (SYNC drops them), then step 3
     Custom DMF DQ_RECEIPT_BEFORE_SHIP (ACT 2)                 step 3
     SALES tables incl. QUARANTINE_* (ACT 1, ACT 11)           step 3
     DQ tables, views, procedures (ACT 2-4)                    step 3
     Task DQ_DAILY_RUN, alert DQ_CRITICAL_ALERT (ACT 12, opt.) step 3 (they live in DMF_DEMO_DB.DQ)
     Notification integration DQ_EMAIL_INT (ACT 12, optional)  step 4 (account-level, separate)

   WHAT CANNOT BE REMOVED (and doesn't need to be)
     Snowflake's own history of scheduled runs lives in the account-wide event table
     SNOWFLAKE.LOCAL.DATA_QUALITY_MONITORING_RESULTS_RAW. It is read-only, costs nothing to keep, and
     simply stops growing once the tables are dropped.
   ===================================================================================== */


/* -------------------------------------------------------------------------------------
   STEP 1: DETACH EVERY DMF THROUGH THE FRAMEWORK ITSELF
   Switches every rule off and calls SYNC, which detaches each one exactly the way it was attached,
   and drops the generated pattern DMFs. This is the "polite" path; step 3 would remove the
   associations anyway, so a failure here is reported but never blocks the cleanup.

   It runs as an anonymous block (EXECUTE IMMEDIATE) so that a missing database or procedure is
   caught by the EXCEPTION handler instead of stopping a "Run all".

   EXPECT one of:
     "Detach step: Attached: 0. Detached: 20. Errors: none"   full demo (ACT 10 added the 20th rule)
     "Detach step: Attached: 0. Detached: 19. Errors: none"   demo stopped before ACT 10
     "Detach step: Attached: 0. Detached: 0. Errors: none"    nothing was attached (before ACT 6)
     "Detach step skipped: ..."                               database or framework not there
   An "Errors:" list here (for example on an ACCEPTED_VALUES rule) is fine: step 3 still removes it.
   ------------------------------------------------------------------------------------- */
USE ROLE SYSADMIN;   -- the owner of DMF_DEMO_DB (see ACT 0 of 01_setup_and_run.sql)

EXECUTE IMMEDIATE $$
DECLARE
  result STRING;
BEGIN
  UPDATE DMF_DEMO_DB.DQ.DQ_RULES SET ACTIVE_FLAG = 'N';      -- every rule becomes "unwanted"
  CALL DMF_DEMO_DB.DQ.SYNC_DQ_RULES();                       -- SYNC detaches every attached rule
  SELECT $1 INTO :result FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()));
  RETURN 'Detach step: ' || result;
EXCEPTION
  WHEN OTHER THEN
    RETURN 'Detach step skipped: ' || SQLERRM || ' (fine: step 3 removes everything anyway)';
END;
$$;


/* -------------------------------------------------------------------------------------
   STEP 2 (optional): SEE WHAT WAS STILL ATTACHED
   Lists rules that SYNC could not detach. Zero rows is the normal result.
   Errors with "does not exist" if the database is already gone; that's fine, skip it.
   ------------------------------------------------------------------------------------- */
-- SELECT RULE_ID, CHECK_TYPE, LAST_ERROR FROM DMF_DEMO_DB.DQ.DQ_RULES WHERE APPLIED_FLAG = 'Y';


/* -------------------------------------------------------------------------------------
   STEP 3: DROP THE DEMO DATABASE
   Removes both schemas and everything in them: tables (and with them every DMF association,
   expectation and schedule), views, procedures, custom and generated DMFs, quarantine tables,
   and the optional task and alert. IF EXISTS makes it safe to run twice.
   EXPECT "DMF_DEMO_DB successfully dropped." On a rerun, IF EXISTS makes it succeed with a note that
   the database was already dropped.
   ------------------------------------------------------------------------------------- */
DROP DATABASE IF EXISTS DMF_DEMO_DB;


/* -------------------------------------------------------------------------------------
   STEP 4: ACCOUNT-LEVEL OBJECTS (only if you created them in ACT 12)
   A notification integration lives outside any database, so step 3 does not remove it.
   ------------------------------------------------------------------------------------- */
-- DROP NOTIFICATION INTEGRATION IF EXISTS DQ_EMAIL_INT;


/* -------------------------------------------------------------------------------------
   STEP 5: CONFIRM
   Should return zero rows. (SHOW is used because it works even when the database is gone.)
   ------------------------------------------------------------------------------------- */
SHOW DATABASES LIKE 'DMF_DEMO_DB';

-- Your session pointed at DMF_DEMO_DB.DQ; pick another database before running anything else.
