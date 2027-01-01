/* =====================================================================================
   LESSON 04: USE AI ON TABLE ROWS
   Read first: 04-ai-on-rows.md

     TICKETS --(only new rows)--> TASK: classify, sentiment, summary --> TICKET_INSIGHTS
   ===================================================================================== */
USE ROLE BREWNEST_ADMIN;
USE WAREHOUSE BREWNEST_WH;
USE SCHEMA BREWNEST_DB.APP;


/* -------------------------------------------------------------------------------------
   STEP 1: CLASSIFY
   Short descriptions help the model choose between similar labels.
   Always try a few rows first: the cost grows with the number of rows.
   ------------------------------------------------------------------------------------- */
SELECT TICKET_ID, BODY,
       AI_CLASSIFY(BODY, [
         {'label': 'technical',        'description': 'machine problems, error codes, cleaning, how to use'},
         {'label': 'returns_refunds',  'description': 'sending a product back, refunds, wrong payments'},
         {'label': 'delivery',         'description': 'shipping, parcels, addresses, delivery time'},
         {'label': 'sales',            'description': 'buying, discounts, questions before an order'},
         {'label': 'feedback',         'description': 'thanks or general opinion, no action needed'}
       ]):labels[0]::STRING AS TOPIC
FROM BREWNEST_DB.APP.TICKETS
LIMIT 5;


/* -------------------------------------------------------------------------------------
   STEP 2: FILTER AND SUMMARISE WITH PLAIN ENGLISH
   ------------------------------------------------------------------------------------- */
-- AI_FILTER answers yes or no for each row, so it can go in a WHERE clause.
-- Be exact: a vague prompt like 'a possible safety danger' also matched error codes, double
-- payments and lost parcels when we tested it. Say what counts and what does not.
SELECT TICKET_ID, BODY
FROM BREWNEST_DB.APP.TICKETS
WHERE AI_FILTER(PROMPT('The customer reports a product that could physically hurt someone or cause a fire '
                    || '(for example burning, smoke, sparks, electric shock or leaking hot water). '
                    || 'Money, delivery and questions do not count. Message: {0}', BODY));
-- Expected: T-08, the burning smell.

-- AI_AGG reads many rows and writes one answer.
SELECT AI_AGG(BODY, 'List the three most common customer problems, one short line each.') AS WEEKLY_SUMMARY
FROM BREWNEST_DB.APP.TICKETS;


/* -------------------------------------------------------------------------------------
   STEP 3: BUILD A SCHEDULED BATCH PIPELINE
   A model call costs money, so each ticket is processed only once. NOT EXISTS does that.
   ------------------------------------------------------------------------------------- */
CREATE TABLE IF NOT EXISTS BREWNEST_DB.APP.TICKET_INSIGHTS (
  TICKET_ID VARCHAR, TOPIC VARCHAR, SENTIMENT VARCHAR, SUMMARY VARCHAR, PROCESSED_AT TIMESTAMP_LTZ
);

CREATE OR REPLACE TASK BREWNEST_DB.APP.ENRICH_TICKETS
  WAREHOUSE = BREWNEST_WH
  SCHEDULE = 'USING CRON 0 6 * * * UTC'           -- every day at 06:00 UTC
AS
INSERT INTO BREWNEST_DB.APP.TICKET_INSIGHTS
SELECT T.TICKET_ID,
       AI_CLASSIFY(T.BODY, [
         {'label': 'technical',        'description': 'machine problems, error codes, cleaning, how to use'},
         {'label': 'returns_refunds',  'description': 'sending a product back, refunds, wrong payments'},
         {'label': 'delivery',         'description': 'shipping, parcels, addresses, delivery time'},
         {'label': 'sales',            'description': 'buying, discounts, questions before an order'},
         {'label': 'feedback',         'description': 'thanks or general opinion, no action needed'}
       ]):labels[0]::STRING,
       AI_SENTIMENT(T.BODY):categories[0]:sentiment::STRING,
       AI_COMPLETE('claude-haiku-4-5', 'Summarise this support message in at most 12 words: ' || T.BODY)::STRING,
       CURRENT_TIMESTAMP()
FROM BREWNEST_DB.APP.TICKETS T
WHERE NOT EXISTS (SELECT 1 FROM BREWNEST_DB.APP.TICKET_INSIGHTS I WHERE I.TICKET_ID = T.TICKET_ID);

-- A new task is switched off. EXECUTE TASK runs it once, now, without starting the schedule.
EXECUTE TASK BREWNEST_DB.APP.ENRICH_TICKETS;


/* -------------------------------------------------------------------------------------
   STEP 4: CHECK IT
   Wait about a minute, then run these.
   ------------------------------------------------------------------------------------- */
SELECT STATE, ERROR_MESSAGE, SCHEDULED_TIME
FROM TABLE(BREWNEST_DB.INFORMATION_SCHEMA.TASK_HISTORY(TASK_NAME => 'ENRICH_TICKETS'))
ORDER BY SCHEDULED_TIME DESC LIMIT 3;

SELECT * FROM BREWNEST_DB.APP.TICKET_INSIGHTS ORDER BY TICKET_ID;            -- Expected: 12 rows

SELECT TOPIC, SENTIMENT, COUNT(*) AS TICKETS                 -- AI output is now normal data
FROM BREWNEST_DB.APP.TICKET_INSIGHTS GROUP BY ALL ORDER BY TICKETS DESC;

-- Prove that old rows are not paid for twice: add one ticket, run again, count again.
INSERT INTO BREWNEST_DB.APP.TICKETS SELECT 'T-13', 'C-100', CURRENT_TIMESTAMP()::TIMESTAMP_NTZ, 'Does the Milk Frother work with oat milk?'
WHERE NOT EXISTS (SELECT 1 FROM BREWNEST_DB.APP.TICKETS WHERE TICKET_ID = 'T-13');
EXECUTE TASK BREWNEST_DB.APP.ENRICH_TICKETS;
-- After a minute: 13 rows, and only T-13 has a new PROCESSED_AT.

-- Optional: ALTER TASK ENRICH_TICKETS RESUME;  starts the daily schedule. SUSPEND stops it.
