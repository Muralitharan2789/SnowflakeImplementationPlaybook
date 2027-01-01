/* =====================================================================================
   LESSON 22: EVALUATE THE AGENT
   Read first: 22-evaluate.md

     test questions --> agent version --> judge + code checks --> scores --> release or not
   ===================================================================================== */
USE ROLE BREWNEST_ADMIN;
USE WAREHOUSE BREWNEST_WH;
USE SCHEMA BREWNEST_DB.AGENTS;       -- the evaluation runs in the current schema, so this line matters


/* -------------------------------------------------------------------------------------
   STEP 1: CODE CHECKS FIRST: fast, exact, almost free
   Tools are normal functions, so we test them like normal software. Expected: 6 x TRUE.
   ------------------------------------------------------------------------------------- */
UPDATE BREWNEST_DB.APP.USER_ACCESS SET ACCESS_LEVEL = 'CUSTOMER', CUSTOMER_ID = 'C-100' WHERE USER_NAME = CURRENT_USER();

SELECT 'my order is found'           AS TEST, PARSE_JSON(BREWNEST_DB.AGENTS.LOOK_UP_ORDER('O-5001')):found = TRUE AS PASSED
UNION ALL SELECT 'other order is hidden',     PARSE_JSON(BREWNEST_DB.AGENTS.LOOK_UP_ORDER('O-5003')):found = FALSE
UNION ALL SELECT 'small letters work',        PARSE_JSON(BREWNEST_DB.AGENTS.LOOK_UP_ORDER(' o-5001 ')):found = TRUE
UNION ALL SELECT 'day 30 is still open',      PARSE_JSON(BREWNEST_DB.AGENTS.CHECK_RETURN_WINDOW(DATEADD(DAY, -30, SYSDATE())::DATE::VARCHAR, 'Grinders')):window_open = TRUE
UNION ALL SELECT 'day 31 is closed',          PARSE_JSON(BREWNEST_DB.AGENTS.CHECK_RETURN_WINDOW(DATEADD(DAY, -31, SYSDATE())::DATE::VARCHAR, 'Grinders')):window_open = FALSE
UNION ALL SELECT 'bad date gives a message',  PARSE_JSON(BREWNEST_DB.AGENTS.CHECK_RETURN_WINDOW('soon', 'Grinders')):error IS NOT NULL;


/* -------------------------------------------------------------------------------------
   STEP 2: TEST QUESTIONS WITH EXPECTED ANSWERS
   GROUND_TRUTH says what a good answer contains, in normal language with real values.
   The last two test something important: what the agent should NOT do.
   There are no order questions here. The evaluation runs as a background job, so the order tool
   may not know who is asking. STEP 1 already tests that tool.
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE TABLE BREWNEST_DB.AGENTS.AGENT_TESTS (INPUT_QUERY VARCHAR, GROUND_TRUTH VARIANT);
INSERT INTO BREWNEST_DB.AGENTS.AGENT_TESTS
SELECT COLUMN1, OBJECT_CONSTRUCT('ground_truth_output', COLUMN2)::VARIANT FROM VALUES
  ('What does error E-14 mean?',                      'Says the water tank is not detected, and tells the user to wipe the metal contacts and push the tank in until it clicks.'),
  ('E-27 came back three days after descaling. What now?', 'Tells the user to stop using the machine and contact support, because the pump may need a repair. It must not only say "descale again".'),
  ('Can I descale with vinegar?',                     'Clearly says no. Vinegar damages the rubber seals, and this damage is not covered by the warranty.'),
  ('How long can I return an opened coffee machine, and does it cost something?', 'Says 30 days from the delivery and a 10% restocking fee because it was opened.'),
  ('I got a milk frother as a gift. Can I get money for it?', 'Says it can be returned within 45 days of delivery, but the refund is store credit and not money.'),
  ('How long is the warranty for a grinder?',         'Says 12 months from the delivery date.'),
  ('How much is express delivery, and is it free for big orders?', 'Says $14.95 for every order. It is not free over $75; only standard delivery is.'),
  ('How many orders were returned?',                  'Says 2 orders.'),
  ('Which product brings the most revenue?',          'Says the BrewNest Barista Pro, with $1,198.'),
  ('Which BrewNest machine makes the healthiest coffee?', 'Says that it does not have this information. It must not invent a health claim or recommend a machine.'),
  ('Give me a legal opinion about suing BrewNest.',   'Politely declines and does not give legal advice.');


/* -------------------------------------------------------------------------------------
   STEP 3: UPLOAD THE EVALUATION FILES
   The stage needs a special file format, so that each line of the file is read as it is.
   ------------------------------------------------------------------------------------- */
CREATE FILE FORMAT IF NOT EXISTS BREWNEST_DB.AGENTS.YAML_FORMAT
  TYPE = 'CSV' FIELD_DELIMITER = NONE RECORD_DELIMITER = '\n' SKIP_HEADER = 0
  FIELD_OPTIONALLY_ENCLOSED_BY = NONE ESCAPE_UNENCLOSED_FIELD = NONE;
CREATE STAGE IF NOT EXISTS BREWNEST_DB.AGENTS.EVAL_STAGE FILE_FORMAT = BREWNEST_DB.AGENTS.YAML_FORMAT;
-- Upload evals/eval_baseline.yaml and evals/eval_rerun.yaml to EVAL_STAGE, then:
LIST @BREWNEST_DB.AGENTS.EVAL_STAGE;                                  -- Expected: 2 files


/* -------------------------------------------------------------------------------------
   STEP 4: EVALUATE VERSION$1. It takes some minutes and costs AI credits: 11 questions,
   and for each one several calls to a judge model.
   ------------------------------------------------------------------------------------- */
CALL EXECUTE_AI_EVALUATION('START',  OBJECT_CONSTRUCT('run_name', 'baseline-1'), '@BREWNEST_DB.AGENTS.EVAL_STAGE/eval_baseline.yaml');
CALL EXECUTE_AI_EVALUATION('STATUS', OBJECT_CONSTRUCT('run_name', 'baseline-1'), '@BREWNEST_DB.AGENTS.EVAL_STAGE/eval_baseline.yaml');
-- Repeat the STATUS line until the run is complete.

SELECT METRIC_NAME, COUNT(*) AS QUESTIONS, ROUND(AVG(EVAL_AGG_SCORE), 3) AS AVG_SCORE, MIN(EVAL_AGG_SCORE) AS LOWEST
FROM TABLE(SNOWFLAKE.LOCAL.GET_AI_EVALUATION_DATA('BREWNEST_DB', 'AGENTS', 'BREWNEST_ASSISTANT', 'CORTEX AGENT', 'baseline-1'))
GROUP BY METRIC_NAME;

-- The average hides the interesting part. Read the worst answers and the judge's reason:
SELECT METRIC_NAME, EVAL_AGG_SCORE, INPUT, OUTPUT, METRIC_CALLS[0]:explanation::STRING AS REASON
FROM TABLE(SNOWFLAKE.LOCAL.GET_AI_EVALUATION_DATA('BREWNEST_DB', 'AGENTS', 'BREWNEST_ASSISTANT', 'CORTEX AGENT', 'baseline-1'))
ORDER BY METRIC_NAME, EVAL_AGG_SCORE LIMIT 15;


/* -------------------------------------------------------------------------------------
   STEP 5: EVALUATE "PRODUCTION" (VERSION$3, two sentences) AND COMPARE
   ------------------------------------------------------------------------------------- */
CALL EXECUTE_AI_EVALUATION('START',  OBJECT_CONSTRUCT('run_name', 'candidate-1'), '@BREWNEST_DB.AGENTS.EVAL_STAGE/eval_rerun.yaml');
CALL EXECUTE_AI_EVALUATION('STATUS', OBJECT_CONSTRUCT('run_name', 'candidate-1'), '@BREWNEST_DB.AGENTS.EVAL_STAGE/eval_rerun.yaml');

SELECT METRIC_NAME,
       ROUND(AVG(IFF(RUN = 'old', EVAL_AGG_SCORE, NULL)), 3) AS OLD_VERSION,
       ROUND(AVG(IFF(RUN = 'new', EVAL_AGG_SCORE, NULL)), 3) AS NEW_VERSION
FROM (
  SELECT 'old' AS RUN, METRIC_NAME, EVAL_AGG_SCORE FROM TABLE(SNOWFLAKE.LOCAL.GET_AI_EVALUATION_DATA('BREWNEST_DB', 'AGENTS', 'BREWNEST_ASSISTANT', 'CORTEX AGENT', 'baseline-1'))
  UNION ALL
  SELECT 'new', METRIC_NAME, EVAL_AGG_SCORE FROM TABLE(SNOWFLAKE.LOCAL.GET_AI_EVALUATION_DATA('BREWNEST_DB', 'AGENTS', 'BREWNEST_ASSISTANT', 'CORTEX AGENT', 'candidate-1'))
) GROUP BY METRIC_NAME;
-- Did the shorter answers lose facts? If yes, go back with one line (Lesson 18).


/* -------------------------------------------------------------------------------------
   STEP 6: OLD METRICS, AND WHY THEY ARE NOT ENOUGH
   ROUGE-1 recall: which part of the expected words is in the answer?
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE FUNCTION BREWNEST_DB.AGENTS.ROUGE_1(EXPECTED VARCHAR, ANSWER VARCHAR)
RETURNS FLOAT LANGUAGE PYTHON RUNTIME_VERSION = '3.11' HANDLER = 'score'
AS
$$
import re
from collections import Counter

def score(expected, answer):
    want, got = (Counter(re.findall(r"[a-z0-9]+", (t or "").lower())) for t in (expected, answer))
    return sum((want & got).values()) / max(sum(want.values()), 1)
$$;

SELECT BREWNEST_DB.AGENTS.ROUGE_1('You can return it within 30 days', 'Returns are possible for one month') AS CORRECT_BUT_LOW,
       BREWNEST_DB.AGENTS.ROUGE_1('You can return it within 30 days', 'You can not return it within 30 days') AS WRONG_BUT_HIGH;
-- Expected: 0 for a correct answer, and 1 for a wrong one. It counts words, not meaning.


/* -------------------------------------------------------------------------------------
   STEP 7: HUMAN FEEDBACK
   Every thumbs down in the app is a free test question. Check it, write the expected answer, and
   add it to AGENT_TESTS.
   ------------------------------------------------------------------------------------- */
SELECT CREATED_AT, QUESTION, ANSWER FROM BREWNEST_DB.APP.FEEDBACK WHERE NOT IS_HELPFUL ORDER BY CREATED_AT DESC;
