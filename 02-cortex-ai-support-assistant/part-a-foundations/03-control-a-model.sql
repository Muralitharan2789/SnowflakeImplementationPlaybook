/* =====================================================================================
   LESSON 03: CALL AND CONTROL A MODEL
   Read first: 03-control-a-model.md
   ===================================================================================== */
USE ROLE BREWNEST_ADMIN;
USE WAREHOUSE BREWNEST_WH;
USE SCHEMA BREWNEST_DB.APP;


/* -------------------------------------------------------------------------------------
   STEP 1: A WEAK PROMPT AND A STRONG PROMPT
   The strong prompt has four parts: ROLE, CONTEXT, TASK, FORMAT.
   ------------------------------------------------------------------------------------- */
SELECT AI_COMPLETE('claude-haiku-4-5', 'Write a reply about a slow coffee machine.') AS WEAK_PROMPT;

SELECT AI_COMPLETE('claude-haiku-4-5', $$
ROLE: You are a support agent at BrewNest, a coffee machine shop. You are polite and brief.
CONTEXT: The customer's BrewNest Duo shows error E-27. E-27 means low pump pressure. The usual cause is limescale. The first step is a full descaling cycle.
TASK: Write a reply to the customer.
FORMAT: Two sentences at most. End with one question.
$$) AS STRONG_PROMPT;


/* -------------------------------------------------------------------------------------
   STEP 2: SHOW EXAMPLES (FEW-SHOT)
   When a rule is hard to describe, show two or three examples.
   ------------------------------------------------------------------------------------- */
SELECT TICKET_ID, BODY,
       AI_COMPLETE('claude-haiku-4-5', $$Give each support message a priority: P1, P2 or P3. Return only the label.

Message: The machine is on fire!
Priority: P1
Message: My parcel is three days late.
Priority: P2
Message: What colours does the Solo come in?
Priority: P3
Message: $$ || BODY || $$
Priority:$$) AS PRIORITY
FROM TICKETS
WHERE TICKET_ID IN ('T-02', 'T-08', 'T-12');
-- Expected: T-08 (burning smell) is P1.


/* -------------------------------------------------------------------------------------
   STEP 3: ASK FOR STEPS (CHAIN-OF-THOUGHT)
   Working in steps helps with questions that combine several rules.
   ------------------------------------------------------------------------------------- */
SELECT AI_COMPLETE('claude-haiku-4-5', $$
Rules: Grinders can be returned within 30 days of delivery. An opened grinder has a 10% restocking fee.
Case: A $129.00 grinder was delivered 12 days ago. The box is open.
First write each check on its own line. Then write "Decision:" and the refund amount.
$$) AS STEP_BY_STEP;
-- Expected: allowed, refund $116.10. Good for learning. In production, SQL does the sum.


/* -------------------------------------------------------------------------------------
   STEP 4: THE SETTINGS
     temperature  0 = most likely words, stable.  1 = more variety.
     top_p        keep only the most likely words until their chances add up to top_p.
     max_tokens   the longest answer allowed. The text is cut off at this point.
   Change temperature OR top_p, not both. Snowflake has no top_k setting. Some new models do
   not accept temperature at all; if you see an error, remove it.
   ------------------------------------------------------------------------------------- */
SELECT N AS RUN_NUMBER,
       AI_COMPLETE(model => 'claude-haiku-4-5',
                   prompt => 'Invent a name for a new BrewNest travel mug. Return only the name. Idea number ' || N,
                   model_parameters => {'temperature': 0}) AS TEMPERATURE_0,
       AI_COMPLETE(model => 'claude-haiku-4-5',
                   prompt => 'Invent a name for a new BrewNest travel mug. Return only the name. Idea number ' || N,
                   model_parameters => {'temperature': 1}) AS TEMPERATURE_1
FROM (SELECT COLUMN1 AS N FROM VALUES (1), (2), (3));

-- See what a call used. show_details returns the token counts together with the answer.
SELECT AI_COMPLETE(model => 'claude-haiku-4-5',
                   prompt => 'Explain limescale in one sentence.',
                   model_parameters => {'temperature': 0, 'max_tokens': 100},
                   show_details => TRUE) AS WITH_DETAILS;


/* -------------------------------------------------------------------------------------
   STEP 5: GET JSON, NOT A PARAGRAPH
   Other programs need fixed fields. response_format makes the model fill in your shape.
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE TEMPORARY TABLE TICKET_JSON AS
SELECT TICKET_ID,
       AI_COMPLETE(
         model           => 'claude-haiku-4-5',
         prompt          => 'Read this support message and fill in the fields. Use an empty string if something is not mentioned. Message: ' || BODY,
         response_format => TYPE OBJECT(topic STRING, product STRING, error_code STRING, is_angry BOOLEAN)
       )::VARIANT AS DATA
FROM TICKETS
WHERE TICKET_ID IN ('T-01', 'T-02', 'T-10');

SELECT TICKET_ID,
       DATA:topic::STRING      AS TOPIC,
       DATA:product::STRING    AS PRODUCT,
       DATA:error_code::STRING AS ERROR_CODE,
       DATA:is_angry::BOOLEAN  AS IS_ANGRY
FROM TICKET_JSON;
-- Expected: T-01 has error_code E-27, and T-02 has is_angry TRUE.


/* -------------------------------------------------------------------------------------
   STEP 6: A CHAT WITH HISTORY
   AI_COMPLETE takes one prompt. The older function COMPLETE also takes a list of messages,
   so we use it here to see what a chat really is: the full history, sent again every time.
     system    = rules from you, the builder
     user      = the customer
     assistant = earlier answers from the model
   ------------------------------------------------------------------------------------- */
-- COMPLETE returns JSON as plain text, so PARSE_JSON is needed before we can read a field.
SELECT PARSE_JSON(SNOWFLAKE.CORTEX.COMPLETE(
  'claude-haiku-4-5',
  [
    {'role': 'system',    'content': 'You are the BrewNest assistant. Answer in one sentence.'},
    {'role': 'user',      'content': 'I have a BrewNest Duo.'},
    {'role': 'assistant', 'content': 'Great choice! How can I help you with your Duo?'},
    {'role': 'user',      'content': 'Which machine do I have?'}
  ],
  {'temperature': 0}
)):choices[0]:messages::STRING AS WITH_HISTORY;
-- Expected: it says Duo. Now delete the first user message and the assistant message, and run it
-- again. The model no longer knows.
