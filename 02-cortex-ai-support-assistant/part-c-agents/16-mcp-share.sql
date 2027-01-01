/* =====================================================================================
   LESSON 16: MCP: SHARE YOUR TOOLS WITH OTHER AI APPS
   Read first: 16-mcp-share.md

     Claude, Cursor, your script --(MCP)--> BREWNEST_MCP --+--> ask_brewnest    (the router agent)
                                                           +--> search_docs     (Cortex Search)
                                                           +--> return_window   (Python function)
   ===================================================================================== */
USE ROLE BREWNEST_ADMIN;
USE WAREHOUSE BREWNEST_WH;
USE SCHEMA BREWNEST_DB.AGENTS;


/* -------------------------------------------------------------------------------------
   STEP 1: CREATE THE MCP SERVER
   There is no machine to install. The "server" is a list of tools with a web address.
   We leave out two things on purpose: SAVE_NOTE (it writes data) and free SQL.
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE MCP SERVER BREWNEST_DB.AGENTS.BREWNEST_MCP
  FROM SPECIFICATION
$$
tools:
  - title: "Ask BrewNest"
    name: ask_brewnest
    type: CORTEX_AGENT_RUN
    identifier: BREWNEST_DB.AGENTS.BREWNEST_ROUTER
    description: "Answers customer questions about BrewNest orders, returns, machine problems, shipping and warranty. Start with this tool."
  - title: "Search BrewNest documents"
    name: search_docs
    type: CORTEX_SEARCH_SERVICE_QUERY
    identifier: BREWNEST_DB.RAG.HELP_SEARCH
    description: "Returns original text from BrewNest policies and help articles. Use it when the exact wording matters."
  - title: "Check a return window"
    name: return_window
    type: GENERIC
    identifier: BREWNEST_DB.AGENTS.CHECK_RETURN_WINDOW
    description: "Says if a BrewNest return is still possible for a delivery date and a product category."
    annotations:
      readOnlyHint: true
      destructiveHint: false
    config:
      type: function
      warehouse: BREWNEST_WH
      input_schema:
        type: object
        properties:
          delivered_date: {type: string, description: "YYYY-MM-DD"}
          category: {type: string, description: "Coffee machines, Grinders, Accessories or Consumables"}
        required: [delivered_date, category]
$$;

DESCRIBE MCP SERVER BREWNEST_DB.AGENTS.BREWNEST_MCP;

-- Access to the server does NOT include access to its tools. Those grants came in Lessons 8, 12
-- and 15. CREATE OR REPLACE removes grants on the server, so run this line again after a change.
GRANT USAGE ON MCP SERVER BREWNEST_DB.AGENTS.BREWNEST_MCP TO ROLE BREWNEST_SUPPORT;


/* -------------------------------------------------------------------------------------
   STEP 2: YOUR SERVER'S WEB ADDRESS
   ------------------------------------------------------------------------------------- */
SELECT 'https://' || LOWER(REPLACE(CURRENT_ORGANIZATION_NAME() || '-' || CURRENT_ACCOUNT_NAME(), '_', '-'))
       || '.snowflakecomputing.com/api/v2/databases/BREWNEST_DB/schemas/AGENTS/mcp-servers/BREWNEST_MCP' AS MCP_URL;


/* -------------------------------------------------------------------------------------
   STEP 3: TEST IT WITH A SMALL PROGRAM
   Do this first; it is the quickest way to find a problem.
     1. Follow python/00_service_user.sql to get a token.
     2. Tell our access table who the program is. We make it the customer Maya Chen.
     3. On your computer:  python python/16_mcp_client.py
   ------------------------------------------------------------------------------------- */
INSERT INTO BREWNEST_DB.APP.USER_ACCESS
SELECT 'BREWNEST_SVC', 'CUSTOMER', 'C-100'
WHERE NOT EXISTS (SELECT 1 FROM BREWNEST_DB.APP.USER_ACCESS WHERE USER_NAME = 'BREWNEST_SVC');


/* -------------------------------------------------------------------------------------
   STEP 4: CONNECT AN AI APP (Claude is the example)
   People sign in with OAuth: the app never sees their password, and each person keeps their
   own permissions. We allow only the small BREWNEST_SUPPORT role.
   NOTE: this creates an account-level object and needs ACCOUNTADMIN.
   ------------------------------------------------------------------------------------- */
USE ROLE ACCOUNTADMIN;
CREATE SECURITY INTEGRATION IF NOT EXISTS BREWNEST_MCP_OAUTH
  TYPE = OAUTH
  OAUTH_CLIENT = CUSTOM
  ENABLED = TRUE
  OAUTH_CLIENT_TYPE = 'CONFIDENTIAL'
  OAUTH_REDIRECT_URI = 'https://claude.ai/api/mcp/auth_callback'   -- use the address your app shows you
  OAUTH_USE_SECONDARY_ROLES = NONE
  ALLOWED_ROLES_LIST = ('BREWNEST_SUPPORT');

-- Shows the client ID and secret. Treat the secret like a password: never save it in a file.
SELECT SYSTEM$SHOW_OAUTH_CLIENT_SECRETS('BREWNEST_MCP_OAUTH');

-- The app signs in with your DEFAULT role. See what yours is now, and write it down:
SET MY_USER = '"' || CURRENT_USER() || '"';
DESCRIBE USER IDENTIFIER($MY_USER);                                -- look for DEFAULT_ROLE
-- If it is not BREWNEST_SUPPORT, change it for the test, and change it back afterwards:
-- ALTER USER IDENTIFIER($MY_USER) SET DEFAULT_ROLE = 'BREWNEST_SUPPORT' DEFAULT_WAREHOUSE = 'BREWNEST_WH';

USE ROLE BREWNEST_ADMIN;
-- Now follow "Connect Claude" in 16-mcp-share.md.
