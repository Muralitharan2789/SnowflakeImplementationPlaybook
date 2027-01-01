/* =====================================================================================
   LESSON 23: OPTIMISE PROMPTS AND MODELS
   Read first: 23-optimise.md

     labelled examples + a metric --> optimiser tries many prompts and models --> you choose

   COST: STEP 4 calls models many hundred times. Run it only if you accept that. STEPS 1 to 3
   are cheap and already teach the main idea.
   ===================================================================================== */
USE ROLE BREWNEST_ADMIN;
USE WAREHOUSE BREWNEST_WH;
USE SCHEMA BREWNEST_DB.APP;


/* -------------------------------------------------------------------------------------
   STEP 1: EXAMPLES WITH THE CORRECT ANSWER
   30 invented messages. Snowflake recommends 50 to 200 for real work.
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE TABLE BREWNEST_DB.APP.LABELLED_TICKETS (BODY VARCHAR, EXPECTED VARCHAR);
INSERT INTO BREWNEST_DB.APP.LABELLED_TICKETS VALUES
  ('My Solo does not switch on any more.', 'TECHNICAL'),
  ('The display shows E-40, what is that?', 'TECHNICAL'),
  ('Water is dripping under the machine.', 'TECHNICAL'),
  ('The coffee is cold since yesterday.', 'TECHNICAL'),
  ('How do I clean the milk pipe?', 'TECHNICAL'),
  ('My grinder is stuck and makes a loud noise.', 'TECHNICAL'),
  ('The steam button does nothing.', 'TECHNICAL'),
  ('I want to send the frother back.', 'RETURN'),
  ('Where is my refund? I sent the box two weeks ago.', 'RETURN'),
  ('You charged me two times for one order.', 'RETURN'),
  ('I do not like the colour. Can I give it back?', 'RETURN'),
  ('The label for my return never came.', 'RETURN'),
  ('Do I get money or a voucher for a gift?', 'RETURN'),
  ('Machine arrived broken, I want my money back.', 'RETURN'),
  ('My parcel is five days late.', 'DELIVERY'),
  ('Tracking says delivered, but I have nothing.', 'DELIVERY'),
  ('Please change my address to 12 Lake Road.', 'DELIVERY'),
  ('Can you deliver on Saturday?', 'DELIVERY'),
  ('How much is express shipping?', 'DELIVERY'),
  ('The courier left the box in the rain.', 'DELIVERY'),
  ('Can I pick up the order myself?', 'DELIVERY'),
  ('Which machine is best for six people?', 'SALES'),
  ('Do you have a student discount?', 'SALES'),
  ('Is the Duo available in red?', 'SALES'),
  ('When will the Barista Pro be in stock?', 'SALES'),
  ('I need an offer for 20 machines.', 'SALES'),
  ('Does the Solo take normal ground coffee? I want to buy one.', 'SALES'),
  ('Thank you, great service!', 'OTHER'),
  ('Are you hiring?', 'OTHER'),
  ('Your new website looks nice.', 'OTHER');


/* -------------------------------------------------------------------------------------
   STEP 2: YOUR OWN AI FUNCTION
   An AI function is a prompt with a name. Everybody calls the same one.
   We start with a lazy prompt, on purpose.
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE AI FUNCTION BREWNEST_DB.APP.LABEL_TICKET(BODY VARCHAR)
RETURNS VARCHAR
AS $$
  AI_COMPLETE('claude-haiku-4-5',
    'Label this message as TECHNICAL, RETURN, DELIVERY, SALES or OTHER: ' || BODY)::VARCHAR
$$;

SELECT BODY, EXPECTED, BREWNEST_DB.APP.LABEL_TICKET(BODY) AS GOT FROM BREWNEST_DB.APP.LABELLED_TICKETS LIMIT 5;
-- It probably writes full sentences, so an exact comparison fails.


/* -------------------------------------------------------------------------------------
   STEP 3: IMPROVE IT YOURSELF, AND MEASURE QUALITY AND SPEED
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE AI FUNCTION BREWNEST_DB.APP.LABEL_TICKET_V2(BODY VARCHAR)
RETURNS VARCHAR
AS $$
  AI_COMPLETE('claude-haiku-4-5',
    'Choose one label for a message to a coffee machine shop. Return only the label.
TECHNICAL: a machine problem, or how to use or clean it
RETURN: sending something back, refunds, wrong payments
DELIVERY: parcels, addresses, shipping time or price
SALES: questions before buying
OTHER: everything else
MESSAGE: ' || BODY)::VARCHAR
$$;

SELECT 'lazy prompt' AS VERSION, ROUND(AVG(IFF(TRIM(BREWNEST_DB.APP.LABEL_TICKET(BODY)) = EXPECTED, 1, 0)), 3) AS EXACT_MATCH FROM BREWNEST_DB.APP.LABELLED_TICKETS
UNION ALL
SELECT 'my prompt',              ROUND(AVG(IFF(TRIM(BREWNEST_DB.APP.LABEL_TICKET_V2(BODY)) = EXPECTED, 1, 0)), 3)            FROM BREWNEST_DB.APP.LABELLED_TICKETS;
-- Expected: a big step up. Look at the wrong ones: sometimes YOUR label is not clear.
SELECT BODY, EXPECTED, BREWNEST_DB.APP.LABEL_TICKET_V2(BODY) AS GOT FROM BREWNEST_DB.APP.LABELLED_TICKETS WHERE TRIM(GOT) <> EXPECTED;


/* -------------------------------------------------------------------------------------
   STEP 4: LET SNOWFLAKE SEARCH FOR A BETTER ONE (optional, costs more)
   It starts with the lazy function, reads the mistakes, writes a new prompt, and tests again.
   Experiments need a "dataset": a copy of the data that cannot change.
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE DATASET BREWNEST_DB.APP.LABELLED_TICKETS_DS;
ALTER DATASET BREWNEST_DB.APP.LABELLED_TICKETS_DS ADD VERSION 'v1' FROM (SELECT BODY, EXPECTED FROM BREWNEST_DB.APP.LABELLED_TICKETS);

CREATE OR REPLACE EXPERIMENT BREWNEST_DB.APP.LABEL_TICKET_OPT
  TYPE = 'AI_FUNCTION_OPTIMIZATION'
  FROM SPECIFICATION $$
function:
  function_name: "BREWNEST_DB.APP.LABEL_TICKET(VARCHAR)"
metrics:
  - name: exact_match
dataset:
  name: BREWNEST_DB.APP.LABELLED_TICKETS_DS
  version: v1
  column_mapping:
    argument_mapping:
      body: BODY
    ground_truth: EXPECTED
optimization:
  models:
    - claude-haiku-4-5
    - llama3.3-70b
  reflection_model: claude-sonnet-4-6
  algorithm: gepa
  strategy: balanced
  budget: light
$$;

EXECUTE EXPERIMENT BREWNEST_DB.APP.LABEL_TICKET_OPT;
SHOW RUNS IN EXPERIMENT BREWNEST_DB.APP.LABEL_TICKET_OPT;             -- repeat until it is finished
SHOW RUN METRICS IN EXPERIMENT BREWNEST_DB.APP.LABEL_TICKET_OPT;      -- quality and cost for each try

-- Choose a run. Take the cheapest one that is good enough. Replace ITER_1 with your choice:
CREATE OR REPLACE AI FUNCTION BREWNEST_DB.APP.LABEL_TICKET_BEST(BODY VARCHAR)
  RETURNS VARCHAR
  FROM EXPERIMENT BREWNEST_DB.APP.LABEL_TICKET_OPT RUN ITER_1;

-- An honest test uses messages that the optimiser has never seen:
SELECT BODY, BREWNEST_DB.APP.LABEL_TICKET_V2(BODY) AS MINE, BREWNEST_DB.APP.LABEL_TICKET_BEST(BODY) AS OPTIMISED FROM BREWNEST_DB.APP.TICKETS;
