/* =====================================================================================
   LESSON 18: VERSION AND RELEASE
   Read first: 18-version-and-release.md

     edit agent_spec.yaml --> new version --> test it --> move the name "production" to it
                                                 |
                                                 +--> problem later? move the name back
   ===================================================================================== */
USE ROLE BREWNEST_ADMIN;
USE WAREHOUSE BREWNEST_WH;
USE SCHEMA BREWNEST_DB.AGENTS;


/* -------------------------------------------------------------------------------------
   STEP 1: NAME THE VERSION THAT WORKS TODAY
   CREATE AGENT in Lesson 14 made VERSION$1 (fixed) and LIVE (your draft).
   Apps should always ask for the name "production", never for a number.
   Write the name in CAPITALS when you call it: Snowflake stores it as PRODUCTION, and
   'BREWNEST_ASSISTANT!production' fails with "Version not found" (error 399535).
   ------------------------------------------------------------------------------------- */
SHOW VERSIONS IN AGENT BREWNEST_DB.AGENTS.BREWNEST_ASSISTANT;

ALTER AGENT BREWNEST_DB.AGENTS.BREWNEST_ASSISTANT MODIFY VERSION VERSION$1 SET ALIAS = PRODUCTION;

CALL BREWNEST_DB.AGENTS.ASK_AGENT('BREWNEST_ASSISTANT!PRODUCTION', 'What does E-31 mean?');


/* -------------------------------------------------------------------------------------
   STEP 2: MAKE A CHANGE IN THE FILE
   The spec lives in deploy/agent_spec.yaml, so Git shows who changed what, and why.
     1. Open the file and find "response:". Change "three sentences" to "two sentences".
     2. Upload it: Snowsight > Ingestion > Add Data > Load files into a Stage >
        BREWNEST_DB.AGENTS.DEPLOY_STAGE, and enter the path  brewnest_assistant
        The file name must stay agent_spec.yaml.
   ------------------------------------------------------------------------------------- */
CREATE STAGE IF NOT EXISTS BREWNEST_DB.AGENTS.DEPLOY_STAGE ENCRYPTION = (TYPE = 'SNOWFLAKE_SSE');
LIST @BREWNEST_DB.AGENTS.DEPLOY_STAGE/brewnest_assistant;            -- Expected: agent_spec.yaml


/* -------------------------------------------------------------------------------------
   STEP 3: CREATE THE NEW VERSION, AND TEST IT WHILE CUSTOMERS STILL USE THE OLD ONE
   ADD VERSION FROM refuses to run while a LIVE draft exists ("There is already a live
   version. Please commit it first."), and a draft cannot be deleted. So we first COMMIT the
   draft: it becomes VERSION$2, an unchanged copy of VERSION$1. The file then becomes VERSION$3.
   An agent that is released from files (STEP 6) should not keep a LIVE draft.
   ------------------------------------------------------------------------------------- */
ALTER AGENT BREWNEST_DB.AGENTS.BREWNEST_ASSISTANT COMMIT COMMENT = 'Snapshot of the Lesson 14 draft';

ALTER AGENT BREWNEST_DB.AGENTS.BREWNEST_ASSISTANT ADD VERSION FROM @BREWNEST_DB.AGENTS.DEPLOY_STAGE/brewnest_assistant
  COMMENT = 'Shorter answers: two sentences';

SHOW VERSIONS IN AGENT BREWNEST_DB.AGENTS.BREWNEST_ASSISTANT;        -- the new one is VERSION$3 on a first run

CALL BREWNEST_DB.AGENTS.ASK_AGENT('BREWNEST_ASSISTANT!PRODUCTION', 'How do I descale my machine?');   -- old
CALL BREWNEST_DB.AGENTS.ASK_AGENT('BREWNEST_ASSISTANT!VERSION$3',  'How do I descale my machine?');   -- new, shorter


/* -------------------------------------------------------------------------------------
   STEP 4: RELEASE, THEN GO BACK
   If you ran this lesson before, your numbers are higher. Use the newest from SHOW VERSIONS.
   ------------------------------------------------------------------------------------- */
ALTER AGENT BREWNEST_DB.AGENTS.BREWNEST_ASSISTANT MODIFY VERSION VERSION$3 SET ALIAS = PRODUCTION;    -- release
ALTER AGENT BREWNEST_DB.AGENTS.BREWNEST_ASSISTANT MODIFY VERSION VERSION$1 SET ALIAS = PRODUCTION;    -- go back (rollback)
ALTER AGENT BREWNEST_DB.AGENTS.BREWNEST_ASSISTANT MODIFY VERSION VERSION$3 SET ALIAS = PRODUCTION;    -- and forward again
SHOW VERSIONS IN AGENT BREWNEST_DB.AGENTS.BREWNEST_ASSISTANT;        -- check: "PRODUCTION" is on VERSION$3

-- Warning: CREATE OR REPLACE AGENT deletes all versions and names. After today, change this
-- agent only with ADD VERSION.


/* -------------------------------------------------------------------------------------
   STEP 5: PROMPTS THAT ARE NOT PART OF AN AGENT
   Snowflake has no separate prompt registry. For prompts in your own procedures, a small
   table does the job: every change is a new row, and one row per prompt is active.
   ------------------------------------------------------------------------------------- */
CREATE TABLE IF NOT EXISTS BREWNEST_DB.APP.PROMPTS (
  PROMPT_NAME VARCHAR, VERSION NUMBER, IS_ACTIVE BOOLEAN, PROMPT_TEXT VARCHAR, REASON VARCHAR,
  CREATED_BY VARCHAR DEFAULT CURRENT_USER(), CREATED_AT TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP()
);
INSERT INTO BREWNEST_DB.APP.PROMPTS (PROMPT_NAME, VERSION, IS_ACTIVE, PROMPT_TEXT, REASON)
SELECT COLUMN1, COLUMN2, COLUMN3, COLUMN4, COLUMN5 FROM VALUES
  ('ticket_summary', 1, FALSE, 'Summarise this support message: ',                       'first version'),
  ('ticket_summary', 2, TRUE,  'Summarise this support message in at most 12 words: ',   'version 1 was too long')
WHERE NOT EXISTS (SELECT 1 FROM BREWNEST_DB.APP.PROMPTS);

SELECT T.TICKET_ID, AI_COMPLETE('claude-haiku-4-5', P.PROMPT_TEXT || T.BODY) AS SUMMARY
FROM BREWNEST_DB.APP.TICKETS T JOIN BREWNEST_DB.APP.PROMPTS P
  ON P.PROMPT_NAME = 'ticket_summary' AND P.IS_ACTIVE
LIMIT 3;


/* -------------------------------------------------------------------------------------
   STEP 6: LET A PROGRAM DO IT
   deploy/release.py does steps 2 to 4 without mistakes: upload, new version, three tests, and
   only then "production". deploy/github_actions_example.yml runs it after each change in Git.
     pip install snowflake-snowpark-python
     python deploy/release.py              (test only)
     python deploy/release.py --promote    (test and release)
   ------------------------------------------------------------------------------------- */
