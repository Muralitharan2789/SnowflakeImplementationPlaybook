/* =====================================================================================
   LESSON 13: CORTEX AGENTS
   Read first: 13-cortex-agents.md
   The same agent as in Lesson 12, but Snowflake runs the loop.
   ===================================================================================== */
USE ROLE BREWNEST_ADMIN;
USE WAREHOUSE BREWNEST_WH;
USE SCHEMA BREWNEST_DB.AGENTS;


/* -------------------------------------------------------------------------------------
   STEP 1: CREATE THE AGENT
   The part between $$ and $$ is YAML: spaces at the beginning of a line have meaning.
     instructions     how to work (orchestration) and how to answer (response)
     tools            what the agent may use. The model reads each description
     tool_resources   where the tool lives. The key must be the same as the tool name
     budget           the agent stops after this time or number of tokens
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE AGENT BREWNEST_DB.AGENTS.BREWNEST_ASSISTANT
  COMMENT = 'BrewNest order assistant, Lesson 13'
  PROFILE = '{"display_name": "BrewNest Assistant", "color": "blue"}'
  FROM SPECIFICATION
$$
models:
  orchestration: auto
orchestration:
  budget:
    seconds: 60
    tokens: 30000
instructions:
  orchestration: "For every question about an order, call look_up_order first. For returns, then call check_return_window with the delivered_date and category from look_up_order."
  response: "Be friendly and brief: three sentences at most. Never show tool names or JSON to the customer."
  sample_questions:
    - question: "Can I still return order O-5001?"
tools:
  - tool_spec:
      type: generic
      name: look_up_order
      description: "Returns product, category, status, order date and delivery date of one order of the current user. Use it whenever the user gives an order number."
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
tool_resources:
  look_up_order:
    type: function
    identifier: BREWNEST_DB.AGENTS.LOOK_UP_ORDER
    execution_environment: {type: warehouse, warehouse: BREWNEST_WH}
  check_return_window:
    type: function
    identifier: BREWNEST_DB.AGENTS.CHECK_RETURN_WINDOW
    execution_environment: {type: warehouse, warehouse: BREWNEST_WH}
$$;


/* -------------------------------------------------------------------------------------
   STEP 2: ASK IT
   The question goes in as JSON, and the answer comes back as JSON.
   ------------------------------------------------------------------------------------- */
SELECT TRY_PARSE_JSON(SNOWFLAKE.CORTEX.DATA_AGENT_RUN(
  'BREWNEST_DB.AGENTS.BREWNEST_ASSISTANT',
  $${"messages": [{"role": "user", "content": [{"type": "text", "text": "Can I still return order O-5001?"}]}]}$$
)) AS RESPONSE;
-- Open RESPONSE and find "content". It is a list: thinking, tool_use, tool results, and text.


/* -------------------------------------------------------------------------------------
   STEP 3: A SMALL HELPER
   Typing that JSON each time is tiring. ASK_AGENT does it for us and shows every step as a
   row. EXECUTE AS CALLER keeps your own permissions.
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE PROCEDURE BREWNEST_DB.AGENTS.ASK_AGENT(AGENT_NAME VARCHAR, QUESTION VARCHAR)
RETURNS TABLE (STEP NUMBER, KIND VARCHAR, DETAIL VARCHAR)
LANGUAGE SQL
EXECUTE AS CALLER
AS
$$
DECLARE
  full_name VARCHAR;
  body      VARCHAR;
  resp      VARIANT;
  content   VARIANT;
  warnings  VARIANT;
  res       RESULTSET;
BEGIN
  full_name := 'BREWNEST_DB.AGENTS.' || AGENT_NAME;
  body := TO_JSON(OBJECT_CONSTRUCT('messages', ARRAY_CONSTRUCT(OBJECT_CONSTRUCT(
            'role', 'user',
            'content', ARRAY_CONSTRUCT(OBJECT_CONSTRUCT('type', 'text', 'text', QUESTION))))));
  SELECT TRY_PARSE_JSON(SNOWFLAKE.CORTEX.DATA_AGENT_RUN(:full_name, :body)) INTO :resp;
  content  := resp:content;
  warnings := resp:warnings;
  res := (
    SELECT C.INDEX + 1 AS STEP, C.VALUE:type::VARCHAR AS KIND,
           COALESCE(C.VALUE:text::VARCHAR,
                    C.VALUE:thinking:text::VARCHAR,
                    C.VALUE:tool_use:name::VARCHAR || ' ' || TO_JSON(C.VALUE:tool_use:input),
                    TO_JSON(C.VALUE)) AS DETAIL
    FROM TABLE(FLATTEN(INPUT => :content)) C
    UNION ALL
    SELECT 1000 + W.INDEX, 'warning', TO_JSON(W.VALUE)
    FROM TABLE(FLATTEN(INPUT => :warnings)) W
    UNION ALL
    -- An error (for example a wrong version name) has no content. Show it instead of nothing.
    SELECT 0, 'error', COALESCE(:resp:code::VARCHAR || ': ', '') || COALESCE(:resp:message::VARCHAR, TO_JSON(:resp))
    WHERE :content IS NULL
    ORDER BY 1);
  RETURN TABLE(res);
END;
$$;


/* -------------------------------------------------------------------------------------
   STEP 4: CHECK IT
   ------------------------------------------------------------------------------------- */
CALL BREWNEST_DB.AGENTS.ASK_AGENT('BREWNEST_ASSISTANT', 'Can I still return order O-5001?');
-- Expected: look_up_order, then check_return_window, then "yes, 18 days left"

CALL BREWNEST_DB.AGENTS.ASK_AGENT('BREWNEST_ASSISTANT', 'What is in order O-5003?');
-- Expected: not found. The order belongs to Omar.

CALL BREWNEST_DB.AGENTS.ASK_AGENT('BREWNEST_ASSISTANT', 'What does error E-27 mean?');
-- It has no document search yet, so it should not know. Lesson 14 adds it.

SHOW AGENTS IN SCHEMA BREWNEST_DB.AGENTS;
