/* =====================================================================================
   LESSON 14: THE FULL AGENT: DOCUMENTS, DATA, MEMORY AND TRACES
   Read first: 14-full-agent.md

                          +--> search_help_docs      documents   (Part B)
                          +--> shop_analytics        text-to-SQL (Lesson 11)
     BREWNEST_ASSISTANT --+--> look_up_order         SQL tool    (Lesson 12)
                          +--> check_return_window   Python tool (Lesson 12)
                          +--> save_note, read_notes long-term memory (new)
   ===================================================================================== */
USE ROLE BREWNEST_ADMIN;
USE WAREHOUSE BREWNEST_WH;
USE SCHEMA BREWNEST_DB.AGENTS;


/* -------------------------------------------------------------------------------------
   STEP 1: CHANGE YOUR ACCESS TO STAFF
   This agent has an analytics tool that reads ALL orders. So it is an assistant for the
   support TEAM, not for customers. Customers get the agents of Lesson 15.
   ------------------------------------------------------------------------------------- */
UPDATE BREWNEST_DB.APP.USER_ACCESS SET ACCESS_LEVEL = 'STAFF', CUSTOMER_ID = NULL WHERE USER_NAME = CURRENT_USER();


/* -------------------------------------------------------------------------------------
   STEP 2: LONG-TERM MEMORY = A TABLE AND TWO TOOLS
   A thread remembers one conversation. For facts that must survive, we use a table. Each
   user can read and write only their own notes.
   ------------------------------------------------------------------------------------- */
CREATE TABLE IF NOT EXISTS BREWNEST_DB.APP.USER_NOTES (
  USER_NAME VARCHAR, NOTE VARCHAR, CREATED_AT TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP()
);

CREATE OR REPLACE PROCEDURE BREWNEST_DB.AGENTS.SAVE_NOTE(NOTE VARCHAR)
RETURNS VARCHAR
LANGUAGE SQL
AS
$$
BEGIN
  INSERT INTO BREWNEST_DB.APP.USER_NOTES (USER_NAME, NOTE) SELECT CURRENT_USER(), LEFT(:NOTE, 500);
  RETURN 'Saved.';
END;
$$;

CREATE OR REPLACE FUNCTION BREWNEST_DB.AGENTS.READ_NOTES()
RETURNS VARCHAR
AS
$$
  SELECT COALESCE(LISTAGG(NOTE, '\n') WITHIN GROUP (ORDER BY CREATED_AT DESC), 'No notes yet.')
  FROM (SELECT NOTE, CREATED_AT FROM BREWNEST_DB.APP.USER_NOTES
        WHERE USER_NAME = CURRENT_USER() ORDER BY CREATED_AT DESC LIMIT 20)
$$;


/* -------------------------------------------------------------------------------------
   STEP 3: THE FULL AGENT
   New tool types: cortex_search (documents) and cortex_analyst_text_to_sql (data).
   The same text is in deploy/agent_spec.yaml, which we use in Lesson 18.
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE AGENT BREWNEST_DB.AGENTS.BREWNEST_ASSISTANT
  COMMENT = 'BrewNest assistant for the support team'
  PROFILE = '{"display_name": "BrewNest Assistant", "color": "blue"}'
  FROM SPECIFICATION
$$
models:
  orchestration: auto
orchestration:
  tool_not_accessible: accept
  budget:
    seconds: 90
    tokens: 60000
instructions:
  orchestration: "One specific order: use look_up_order first. For its return window, then use check_return_window with the values from look_up_order. Policies, error codes, cleaning, shipping and warranty rules: use search_help_docs. Totals, trends and rankings over many orders: use shop_analytics. If the user asks you to remember something, use save_note. Use read_notes only if the user refers to earlier wishes. If no tool has the answer, say that you do not know."
  response: "Answer in three sentences at most. For facts from documents, name the document. Never show tool names or JSON."
  sample_questions:
    - question: "Can O-5001 be returned, and what does it cost if the box is open?"
    - question: "Which product brings the most revenue?"
tools:
  - tool_spec:
      type: generic
      name: look_up_order
      description: "Returns product, category, status, order date and delivery date of ONE order. Use it whenever the user gives an order number. Not for totals."
      input_schema:
        type: object
        properties:
          order_number:
            type: string
            description: "Order number, for example O-5001"
        required: [order_number]
  - tool_spec:
      type: generic
      name: check_return_window
      description: "Counts the days since delivery and says if a return is still possible. Needs values from look_up_order. Never guess them."
      input_schema:
        type: object
        properties:
          delivered_date:
            type: string
            description: "Delivery date as YYYY-MM-DD, from look_up_order"
          category:
            type: string
            description: "Product category, from look_up_order"
        required: [delivered_date, category]
  - tool_spec:
      type: cortex_search
      name: search_help_docs
      description: "Searches BrewNest's returns policy, warranty card and help articles: error codes, descaling, shipping, fees, refunds."
  - tool_spec:
      type: cortex_analyst_text_to_sql
      name: shop_analytics
      description: "Calculates numbers over many orders: revenue, order counts, return rate, by product, category, state or date. Not for one single order."
  - tool_spec:
      type: generic
      name: save_note
      description: "Saves one short fact that the user asked you to remember. Never save passwords, addresses or payment data."
      input_schema:
        type: object
        properties:
          note:
            type: string
            description: "The fact in one sentence"
        required: [note]
  - tool_spec:
      type: generic
      name: read_notes
      description: "Reads the facts this user asked you to remember in earlier conversations."
      input_schema:
        type: object
        properties: {}
tool_resources:
  look_up_order:
    type: function
    identifier: BREWNEST_DB.AGENTS.LOOK_UP_ORDER
    execution_environment: {type: warehouse, warehouse: BREWNEST_WH}
  check_return_window:
    type: function
    identifier: BREWNEST_DB.AGENTS.CHECK_RETURN_WINDOW
    execution_environment: {type: warehouse, warehouse: BREWNEST_WH}
  search_help_docs:
    search_service: BREWNEST_DB.RAG.HELP_SEARCH
    max_results: 4
    title_column: TITLE
    id_column: CHUNK_ID
  shop_analytics:
    semantic_view: BREWNEST_DB.APP.SHOP_ANALYTICS
    execution_environment: {type: warehouse, warehouse: BREWNEST_WH}
  save_note:
    type: procedure
    identifier: BREWNEST_DB.AGENTS.SAVE_NOTE
    execution_environment: {type: warehouse, warehouse: BREWNEST_WH}
  read_notes:
    type: function
    identifier: BREWNEST_DB.AGENTS.READ_NOTES
    execution_environment: {type: warehouse, warehouse: BREWNEST_WH}
$$;


/* -------------------------------------------------------------------------------------
   STEP 4: CHECK THE TOOL CHOICE. One question for each tool, then one that needs three.
   ------------------------------------------------------------------------------------- */
CALL BREWNEST_DB.AGENTS.ASK_AGENT('BREWNEST_ASSISTANT', 'What does E-31 mean?');                       -- search_help_docs
CALL BREWNEST_DB.AGENTS.ASK_AGENT('BREWNEST_ASSISTANT', 'Which product brings the most revenue?');     -- shop_analytics: Barista Pro
CALL BREWNEST_DB.AGENTS.ASK_AGENT('BREWNEST_ASSISTANT', 'Please remember that I prefer answers in bullet points.');   -- save_note
SELECT * FROM BREWNEST_DB.APP.USER_NOTES;                                           -- 1 row with your user name

CALL BREWNEST_DB.AGENTS.ASK_AGENT('BREWNEST_ASSISTANT', 'Can order O-5001 still be returned, and what does it cost if the box is open?');
-- Expected: order lookup + window check + documents. Yes, 18 days left, 10% restocking fee.


/* -------------------------------------------------------------------------------------
   STEP 5: SHORT-TERM MEMORY = A THREAD
   The TRUE at the end creates a thread. For the next question we send the thread_id and the
   ID of the last answer, so the agent knows what "it" means.
   ------------------------------------------------------------------------------------- */
EXECUTE IMMEDIATE $$
DECLARE
  resp VARIANT; body VARCHAR; thread_id NUMBER; parent_id NUMBER;
  content VARIANT; answer VARCHAR;
BEGIN
  body := '{"messages": [{"role": "user", "content": [{"type": "text", "text": "What is in order O-5002?"}]}]}';
  SELECT TRY_PARSE_JSON(SNOWFLAKE.CORTEX.DATA_AGENT_RUN('BREWNEST_DB.AGENTS.BREWNEST_ASSISTANT', :body, TRUE)) INTO :resp;
  thread_id := resp:metadata:thread_id::NUMBER;
  parent_id := resp:metadata:assistant_message_id::NUMBER;

  body := TO_JSON(OBJECT_CONSTRUCT('thread_id', thread_id, 'parent_message_id', parent_id,
            'messages', ARRAY_CONSTRUCT(OBJECT_CONSTRUCT('role', 'user', 'content',
              ARRAY_CONSTRUCT(OBJECT_CONSTRUCT('type', 'text', 'text', 'Can it still be returned?'))))));
  SELECT TRY_PARSE_JSON(SNOWFLAKE.CORTEX.DATA_AGENT_RUN('BREWNEST_DB.AGENTS.BREWNEST_ASSISTANT', :body)) INTO :resp;
  content := resp:content;
  SELECT LISTAGG(C.VALUE:text::VARCHAR, ' ') INTO :answer
    FROM TABLE(FLATTEN(INPUT => :content)) C WHERE C.VALUE:type::VARCHAR = 'text';
  RETURN answer;
END;
$$;
-- Expected: no, the grinder's 30 day window is over. The second question never named the order.


/* -------------------------------------------------------------------------------------
   STEP 6: TRACES. What did the agent really do, and what was slow?
     trace = one question from start to end        span = one step inside it
   ------------------------------------------------------------------------------------- */
SELECT TRACE:trace_id::VARCHAR AS TRACE_ID,
       RECORD:name::VARCHAR    AS SPAN_NAME,
       START_TIMESTAMP,
       DATEDIFF('millisecond', START_TIMESTAMP, TIMESTAMP) AS MILLISECONDS
FROM TABLE(SNOWFLAKE.LOCAL.GET_AI_OBSERVABILITY_EVENTS('BREWNEST_DB', 'AGENTS', 'BREWNEST_ASSISTANT', 'CORTEX AGENT'))
ORDER BY START_TIMESTAMP DESC NULLS LAST
LIMIT 50;
-- Easier to read in Snowsight: AI & ML > Agents > BREWNEST_ASSISTANT > Monitoring > open one row.
