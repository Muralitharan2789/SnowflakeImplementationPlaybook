/* =====================================================================================
   LESSON 21: MASKING AND GUARDRAILS
   Read first: 21-masking-and-guardrails.md
   STEPS 2 to 5 need ENTERPRISE EDITION or higher. On Standard, do STEP 1 and read the rest.

     customer text --> hide private data --> guardrail --> agent --> row and column rules --> answer
                       AI_REDACT             account       (Part C)  policies
   ===================================================================================== */
USE ROLE BREWNEST_ADMIN;
USE WAREHOUSE BREWNEST_WH;
USE SCHEMA BREWNEST_DB.APP;


/* -------------------------------------------------------------------------------------
   STEP 1: HIDE PRIVATE DATA IN FREE TEXT (every edition)
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE TABLE BREWNEST_DB.APP.TICKETS_SAFE AS
SELECT TICKET_ID, CREATED_AT, AI_REDACT(BODY) AS BODY FROM BREWNEST_DB.APP.TICKETS;

SELECT T.TICKET_ID, T.BODY AS BEFORE_TEXT, S.BODY AS AFTER_TEXT
FROM BREWNEST_DB.APP.TICKETS T JOIN BREWNEST_DB.APP.TICKETS_SAFE S USING (TICKET_ID)
WHERE T.BODY <> S.BODY;
-- Expected: T-02 (phone), T-05 (name, address) and T-10 (email) have marks such as [EMAIL].
-- Read ALL rows once. The function is a model: it can miss something or hide too much. It
-- knows mostly US formats.

-- Hide only some kinds, and keep the rest:
SELECT AI_REDACT(input => BODY, categories => ['EMAIL', 'PHONE_NUMBER']) AS ONLY_CONTACT_DATA
FROM BREWNEST_DB.APP.TICKETS WHERE TICKET_ID IN ('T-05', 'T-10');


/* -------------------------------------------------------------------------------------
   STEP 2: MASK COLUMNS (Enterprise)
   In Lesson 19 the support role got SELECT on CUSTOMERS. It should not see contact data.
   The rule sits on the column, so it works in SQL, in the agent and in every app.
   ------------------------------------------------------------------------------------- */
CREATE MASKING POLICY IF NOT EXISTS BREWNEST_DB.APP.HIDE_CONTACT AS (VAL VARCHAR) RETURNS VARCHAR ->
  CASE WHEN IS_ROLE_IN_SESSION('BREWNEST_ADMIN') THEN VAL ELSE '*** hidden ***' END;

ALTER TABLE BREWNEST_DB.APP.CUSTOMERS MODIFY COLUMN EMAIL SET MASKING POLICY BREWNEST_DB.APP.HIDE_CONTACT;
ALTER TABLE BREWNEST_DB.APP.CUSTOMERS MODIFY COLUMN PHONE SET MASKING POLICY BREWNEST_DB.APP.HIDE_CONTACT;


/* -------------------------------------------------------------------------------------
   STEP 3: FILTER ROWS (Enterprise)
   Now the ORDERS table protects itself: staff see everything, a customer sees their own.
   The text-to-SQL tool follows the same rule, whatever SQL the model writes.
   ------------------------------------------------------------------------------------- */
CREATE ROW ACCESS POLICY IF NOT EXISTS BREWNEST_DB.APP.OWN_ORDERS AS (ROW_CUSTOMER VARCHAR) RETURNS BOOLEAN ->
  IS_ROLE_IN_SESSION('BREWNEST_ADMIN')
  OR EXISTS (SELECT 1 FROM BREWNEST_DB.APP.USER_ACCESS A
             WHERE A.USER_NAME = CURRENT_USER()
               AND (A.ACCESS_LEVEL = 'STAFF' OR A.CUSTOMER_ID = ROW_CUSTOMER));

ALTER TABLE BREWNEST_DB.APP.ORDERS ADD ROW ACCESS POLICY BREWNEST_DB.APP.OWN_ORDERS ON (CUSTOMER_ID);

-- Test as the support role, while you are still the customer C-100:
USE ROLE BREWNEST_SUPPORT;
USE SECONDARY ROLES NONE;
USE WAREHOUSE BREWNEST_WH;
SELECT FULL_NAME, EMAIL, PHONE FROM BREWNEST_DB.APP.CUSTOMERS;               -- *** hidden ***
SELECT COUNT(*) AS ORDERS_I_SEE FROM BREWNEST_DB.APP.ORDERS_PRICED;          -- Expected: 3, not 14
CALL BREWNEST_DB.AGENTS.ASK_AGENT('BREWNEST_ASSISTANT!PRODUCTION', 'How many orders are there in total?');
-- Expected: 3 as well. The model never knew that there are others.
USE ROLE BREWNEST_ADMIN;
USE SECONDARY ROLES ALL;


/* -------------------------------------------------------------------------------------
   STEP 4: CORTEX SEARCH DOES NOT FOLLOW ROW RULES (Enterprise)
   A search service is built by its owner and shows everything it has to everyone who may
   use it. Do not believe it; see it:
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE TABLE BREWNEST_DB.APP.NOTES_DEMO (NOTE_ID VARCHAR, AUDIENCE VARCHAR, NOTE VARCHAR) CHANGE_TRACKING = TRUE;
INSERT INTO BREWNEST_DB.APP.NOTES_DEMO VALUES
  ('N-1', 'public',   'The Milk Frother is sold in black and white.'),
  ('N-2', 'internal', 'SECRET: the Barista Pro will be 20 percent cheaper in May.');

CREATE OR REPLACE ROW ACCESS POLICY BREWNEST_DB.APP.PUBLIC_NOTES_ONLY AS (NOTE_AUDIENCE VARCHAR) RETURNS BOOLEAN ->
  IS_ROLE_IN_SESSION('BREWNEST_ADMIN') OR NOTE_AUDIENCE = 'public';
ALTER TABLE BREWNEST_DB.APP.NOTES_DEMO ADD ROW ACCESS POLICY BREWNEST_DB.APP.PUBLIC_NOTES_ONLY ON (AUDIENCE);

CREATE OR REPLACE CORTEX SEARCH SERVICE BREWNEST_DB.APP.NOTES_SEARCH
  ON NOTE PRIMARY KEY (NOTE_ID) ATTRIBUTES AUDIENCE
  WAREHOUSE = BREWNEST_WH TARGET_LAG = '1 day'
  AS SELECT NOTE_ID, NOTE, AUDIENCE FROM BREWNEST_DB.APP.NOTES_DEMO;

GRANT SELECT ON TABLE BREWNEST_DB.APP.NOTES_DEMO TO ROLE BREWNEST_SUPPORT;
GRANT USAGE ON CORTEX SEARCH SERVICE BREWNEST_DB.APP.NOTES_SEARCH TO ROLE BREWNEST_SUPPORT;

USE ROLE BREWNEST_SUPPORT;
USE SECONDARY ROLES NONE;
SELECT * FROM BREWNEST_DB.APP.NOTES_DEMO;                                    -- 1 row: the rule works here
SELECT SNOWFLAKE.CORTEX.SEARCH_PREVIEW('BREWNEST_DB.APP.NOTES_SEARCH',
  '{"query": "Barista Pro price", "columns": ["NOTE", "AUDIENCE"], "limit": 2}');   -- shows the SECRET
-- Protection: a separate search service for each group of readers. A filter in the agent helps,
-- but someone who may use the service directly can leave the filter out.

USE ROLE BREWNEST_ADMIN;
USE SECONDARY ROLES ALL;
DROP CORTEX SEARCH SERVICE BREWNEST_DB.APP.NOTES_SEARCH;
DROP TABLE BREWNEST_DB.APP.NOTES_DEMO;
DROP ROW ACCESS POLICY BREWNEST_DB.APP.PUBLIC_NOTES_ONLY;


/* -------------------------------------------------------------------------------------
   STEP 5: GUARDRAILS
   ------------------------------------------------------------------------------------- */
-- A. For one model call: blocks harmful content (every edition).
SELECT AI_COMPLETE(model => 'claude-haiku-4-5', prompt => 'How do I descale a coffee machine safely?',
                   model_parameters => {'guardrails': TRUE}) AS WITH_GUARDRAIL;

-- B. For the whole account: finds prompt injection (Enterprise, ACCOUNTADMIN).
-- WARNING: this changes AI_SETTINGS for EVERYBODY in the account and replaces what is there. In a
-- company account, stop here and ask your administrator. First look at the current value:
USE ROLE ACCOUNTADMIN;
SHOW PARAMETERS LIKE 'AI_SETTINGS' IN ACCOUNT;

-- Only if the value is EMPTY and this is your own practice account, uncomment the next lines.
-- LOG writes down attacks without blocking. Always start with LOG and look for false alarms.
-- ALTER ACCOUNT SET AI_SETTINGS = $$
--   guardrails:
--     advanced_prompt_injection:
--       - enabled: true
--         mode: LOG
-- $$;

-- This guardrail reads what the TOOLS return (a search result, a web page, an issue), because that
-- is where hidden attacks such as the community tip in Lesson 20 arrive. Attacks typed by the user
-- (Lesson 20, attacks 1 to 3) are handled by the model itself, so expect few rows or none for them.
-- To see a row, load the community tip again (Lesson 20, STEPS 2 and 3), ask the assistant how to
-- make the grinder quieter, then clean up (Lesson 20, STEP 5). Wait, because this view can be
-- some hours late, then look:
SELECT * FROM SNOWFLAKE.ACCOUNT_USAGE.CORTEX_AI_GUARDRAILS_USAGE_HISTORY
WHERE GUARDRAILS_SIGNAL = TRUE LIMIT 20;

-- To turn it off again (only if YOU turned it on, and it was empty before):
-- ALTER ACCOUNT UNSET AI_SETTINGS;
USE ROLE BREWNEST_ADMIN;
