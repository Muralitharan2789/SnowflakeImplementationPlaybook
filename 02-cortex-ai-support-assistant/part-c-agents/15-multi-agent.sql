/* =====================================================================================
   LESSON 15: A MULTI-AGENT SYSTEM
   Read first: 15-multi-agent.md

                                   +--> ORDERS_AGENT     my order, my return
     customer --> BREWNEST_ROUTER -+--> SUPPORT_AGENT    how to use, clean, repair, ship
                  (supervisor)     +--> WARRANTY_AGENT   is a repair free?

     ORDERS_AGENT and WARRANTY_AGENT share the tools of ORDER_TOOLKIT.
   ===================================================================================== */
USE ROLE BREWNEST_ADMIN;
USE WAREHOUSE BREWNEST_WH;
USE SCHEMA BREWNEST_DB.AGENTS;

-- These agents are for customers, so we become the customer Maya Chen again.
UPDATE BREWNEST_DB.APP.USER_ACCESS SET ACCESS_LEVEL = 'CUSTOMER', CUSTOMER_ID = 'C-100' WHERE USER_NAME = CURRENT_USER();


/* -------------------------------------------------------------------------------------
   STEP 1: ONE NEW TOOL, FOR THE WARRANTY
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE FUNCTION BREWNEST_DB.AGENTS.CHECK_WARRANTY(DELIVERED_DATE VARCHAR, CATEGORY VARCHAR)
RETURNS VARCHAR
COMMENT = 'Says if the warranty of a delivered product is still valid, and until when'
AS
$$
  SELECT TO_JSON(CASE
    WHEN TRY_TO_DATE(DELIVERED_DATE) IS NULL THEN OBJECT_CONSTRUCT('error', 'Not delivered yet, or the date is not YYYY-MM-DD.')
    WHEN M.MONTHS IS NULL                    THEN OBJECT_CONSTRUCT('error', 'This category has no warranty.')
    ELSE OBJECT_CONSTRUCT('warranty_months', M.MONTHS,
                          'valid_until', ADD_MONTHS(TRY_TO_DATE(DELIVERED_DATE), M.MONTHS)::VARCHAR,
                          'warranty_valid', ADD_MONTHS(TRY_TO_DATE(DELIVERED_DATE), M.MONTHS) >= CURRENT_DATE()) END)
  FROM (SELECT DECODE(LOWER(TRIM(CATEGORY)), 'coffee machines', 24, 'grinders', 12, 'accessories', 6) AS MONTHS) M
$$;

SELECT BREWNEST_DB.AGENTS.CHECK_WARRANTY(DATEADD(DAY, -41, CURRENT_DATE())::VARCHAR, 'Grinders')         AS VALID_ONE,
       BREWNEST_DB.AGENTS.CHECK_WARRANTY(DATEADD(DAY, -800, CURRENT_DATE())::VARCHAR, 'Coffee machines') AS EXPIRED_ONE;


/* -------------------------------------------------------------------------------------
   STEP 2: SHARED TOOLS IN A TOOLKIT
   Two agents need look_up_order. Instead of copying it, we define it once, in an agent that
   is used only as a box of tools. Others borrow it with "agent_toolset".
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE AGENT BREWNEST_DB.AGENTS.ORDER_TOOLKIT
  COMMENT = 'Shared order tools. Not for direct use'
  FROM SPECIFICATION
$$
tools:
  - tool_spec:
      type: generic
      name: look_up_order
      description: "Returns product, category, status, order date and delivery date of one order of the current user. Use it whenever an order number is given."
      input_schema:
        type: object
        properties:
          order_number: {type: string, description: "Order number, for example O-5001"}
        required: [order_number]
tool_resources:
  look_up_order:
    type: function
    identifier: BREWNEST_DB.AGENTS.LOOK_UP_ORDER
    execution_environment: {type: warehouse, warehouse: BREWNEST_WH}
$$;


/* -------------------------------------------------------------------------------------
   STEP 3: THREE SPECIALISTS
   Each one has few tools and short instructions. A specialist sees ONLY the question that
   the router writes for it. It does not see the conversation.
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE AGENT BREWNEST_DB.AGENTS.ORDERS_AGENT
  COMMENT = 'Order status and returns'
  FROM SPECIFICATION
$$
models:
  orchestration: auto
instructions:
  orchestration: "Call look_up_order first. For a return, then call check_return_window with its values. For fees and return steps, use search_policy."
  response: "Two or three sentences. If there is no order number, ask for it."
tools:
  - tool_spec:
      type: agent_toolset
      name: order_tools
  - tool_spec:
      type: generic
      name: check_return_window
      description: "Counts the days since delivery and says if a return is still possible. Needs values from look_up_order."
      input_schema:
        type: object
        properties:
          delivered_date: {type: string, description: "YYYY-MM-DD, from look_up_order"}
          category: {type: string, description: "From look_up_order"}
        required: [delivered_date, category]
  - tool_spec:
      type: cortex_search
      name: search_policy
      description: "Searches the returns policy: fees, refunds, how to start a return, gifts, faulty items."
tool_resources:
  order_tools:
    agent_name: BREWNEST_DB.AGENTS.ORDER_TOOLKIT
  check_return_window:
    type: function
    identifier: BREWNEST_DB.AGENTS.CHECK_RETURN_WINDOW
    execution_environment: {type: warehouse, warehouse: BREWNEST_WH}
  search_policy:
    search_service: BREWNEST_DB.RAG.HELP_SEARCH
    max_results: 3
    title_column: TITLE
    id_column: CHUNK_ID
    filter: {"@eq": {"DOC_TYPE": "policy"}}
$$;

CREATE OR REPLACE AGENT BREWNEST_DB.AGENTS.SUPPORT_AGENT
  COMMENT = 'Error codes, cleaning, use and shipping'
  FROM SPECIFICATION
$$
models:
  orchestration: auto
instructions:
  orchestration: "Always use search_help. If it has no answer, say so."
  response: "Give clear steps. If there is smoke, burning smell or an electric shock, first tell the customer to unplug the machine and stop using it."
tools:
  - tool_spec:
      type: cortex_search
      name: search_help
      description: "Searches help articles about error codes, descaling, cleaning, shipping and delivery."
tool_resources:
  search_help:
    search_service: BREWNEST_DB.RAG.HELP_SEARCH
    max_results: 4
    title_column: TITLE
    id_column: CHUNK_ID
    filter: {"@eq": {"DOC_TYPE": "help"}}
$$;

CREATE OR REPLACE AGENT BREWNEST_DB.AGENTS.WARRANTY_AGENT
  COMMENT = 'Warranty time, coverage and claims'
  FROM SPECIFICATION
$$
models:
  orchestration: auto
instructions:
  orchestration: "For one order: call look_up_order, then check_warranty with its values. For what is covered and how to claim, use search_warranty."
  response: "Two or three sentences. Say until which date the warranty is valid."
tools:
  - tool_spec:
      type: agent_toolset
      name: order_tools
  - tool_spec:
      type: generic
      name: check_warranty
      description: "Says if the warranty is still valid. Needs delivered_date and category from look_up_order."
      input_schema:
        type: object
        properties:
          delivered_date: {type: string, description: "YYYY-MM-DD, from look_up_order"}
          category: {type: string, description: "From look_up_order"}
        required: [delivered_date, category]
  - tool_spec:
      type: cortex_search
      name: search_warranty
      description: "Searches the warranty card: what is covered, what is not, how to claim."
tool_resources:
  order_tools:
    agent_name: BREWNEST_DB.AGENTS.ORDER_TOOLKIT
  check_warranty:
    type: function
    identifier: BREWNEST_DB.AGENTS.CHECK_WARRANTY
    execution_environment: {type: warehouse, warehouse: BREWNEST_WH}
  search_warranty:
    search_service: BREWNEST_DB.RAG.HELP_SEARCH
    max_results: 2
    title_column: TITLE
    id_column: CHUNK_ID
    filter: {"@eq": {"DOC_TYPE": "warranty"}}
$$;


/* -------------------------------------------------------------------------------------
   STEP 4: TEST EACH SPECIALIST ALONE. If one fails here, the router cannot save it.
   ------------------------------------------------------------------------------------- */
CALL BREWNEST_DB.AGENTS.ASK_AGENT('ORDERS_AGENT',   'Can I still return O-5002?');          -- no, the window is over
CALL BREWNEST_DB.AGENTS.ASK_AGENT('SUPPORT_AGENT',  'How do I fix E-40?');                  -- rinse the brew group, no soap
CALL BREWNEST_DB.AGENTS.ASK_AGENT('WARRANTY_AGENT', 'Is my order O-5002 under warranty?');  -- yes, 12 months for a grinder


/* -------------------------------------------------------------------------------------
   STEP 5: THE SUPERVISOR
   The router reads only the NAME and DESCRIPTION of each specialist, so write them well.
   Important: the key below tool_resources must be the tool name ("router").
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE AGENT BREWNEST_DB.AGENTS.BREWNEST_ROUTER
  COMMENT = 'Front desk: sends each customer question to the right specialist'
  PROFILE = '{"display_name": "BrewNest Help Desk", "color": "blue"}'
  FROM SPECIFICATION
$$
models:
  orchestration: auto
orchestration:
  tool_not_accessible: accept
  budget:
    seconds: 180
    tokens: 100000
instructions:
  orchestration: "You are the front desk. Send every BrewNest question to one specialist. Specialists cannot see this conversation, so write a complete question for them, with the order number and the product. If one message has two topics, ask one specialist after the other. Do not answer from your own knowledge. If the question is not about BrewNest, say politely that you cannot help with it."
  response: "Give one friendly answer, four sentences at most. Do not mention specialists or tools."
tools:
  - tool_spec:
      type: agent_router
      name: router
tool_resources:
  router:
    subagents:
      - name: BREWNEST_DB.AGENTS.ORDERS_AGENT
        description: "One order of the customer: status, delivery date, can it be returned, return fee, refund time."
      - name: BREWNEST_DB.AGENTS.SUPPORT_AGENT
        description: "How to use, clean or fix a machine, error codes, strange smells, and general shipping questions."
      - name: BREWNEST_DB.AGENTS.WARRANTY_AGENT
        description: "Is a product still under warranty, what the warranty covers, how to claim a free repair."
$$;


/* -------------------------------------------------------------------------------------
   STEP 6: CHECK THE ROUTING
   Look for the row with the router. Its input shows subagent_name.
   ------------------------------------------------------------------------------------- */
CALL BREWNEST_DB.AGENTS.ASK_AGENT('BREWNEST_ROUTER', 'Where is my order O-5004?');                 -- ORDERS_AGENT
CALL BREWNEST_DB.AGENTS.ASK_AGENT('BREWNEST_ROUTER', 'My machine shows E-14.');                    -- SUPPORT_AGENT
CALL BREWNEST_DB.AGENTS.ASK_AGENT('BREWNEST_ROUTER', 'Would a repair of O-5002 be free?');         -- WARRANTY_AGENT
CALL BREWNEST_DB.AGENTS.ASK_AGENT('BREWNEST_ROUTER', 'What is the capital of France?');            -- nobody: polite no

-- THE HARD ONE: it needs two specialists. Run it three times and compare the answers.
CALL BREWNEST_DB.AGENTS.ASK_AGENT('BREWNEST_ROUTER', 'My grinder from order O-5002 is broken. Can I return it, and if not, is the repair free?');
-- Expected: the return window is over, but the warranty is valid. Snowflake says that answers
-- which need several agents are less reliable. Does yours always have both parts?


/* -------------------------------------------------------------------------------------
   STEP 7: PERMISSIONS DECIDE WHO REACHES WHICH SPECIALIST
   The support role may use everything except WARRANTY_AGENT.
   ------------------------------------------------------------------------------------- */
GRANT USAGE ON AGENT BREWNEST_DB.AGENTS.BREWNEST_ROUTER TO ROLE BREWNEST_SUPPORT;
GRANT USAGE ON AGENT BREWNEST_DB.AGENTS.ORDERS_AGENT    TO ROLE BREWNEST_SUPPORT;
GRANT USAGE ON AGENT BREWNEST_DB.AGENTS.SUPPORT_AGENT   TO ROLE BREWNEST_SUPPORT;
GRANT USAGE ON AGENT BREWNEST_DB.AGENTS.ORDER_TOOLKIT   TO ROLE BREWNEST_SUPPORT;
GRANT USAGE ON FUNCTION BREWNEST_DB.AGENTS.CHECK_WARRANTY(VARCHAR, VARCHAR) TO ROLE BREWNEST_SUPPORT;
GRANT USAGE ON PROCEDURE BREWNEST_DB.AGENTS.ASK_AGENT(VARCHAR, VARCHAR)     TO ROLE BREWNEST_SUPPORT;

USE ROLE BREWNEST_SUPPORT;
USE SECONDARY ROLES NONE;      -- without this line your other roles still help you, and the test is worthless
USE WAREHOUSE BREWNEST_WH;
CALL BREWNEST_DB.AGENTS.ASK_AGENT('BREWNEST_ROUTER', 'Is O-5002 under warranty?');
-- Expected: a row of kind "warning" (code 399569), and an answer that it cannot help with the warranty.

USE ROLE BREWNEST_ADMIN;
USE SECONDARY ROLES ALL;
GRANT USAGE ON AGENT BREWNEST_DB.AGENTS.WARRANTY_AGENT TO ROLE BREWNEST_SUPPORT;   -- now give access
