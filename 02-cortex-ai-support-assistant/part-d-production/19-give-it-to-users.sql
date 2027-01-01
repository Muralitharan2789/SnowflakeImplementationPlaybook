/* =====================================================================================
   LESSON 19: GIVE IT TO USERS
   Read first: 19-give-it-to-users.md

     support team  --> Snowflake CoWork --> BREWNEST_ASSISTANT
     customers     --> Streamlit app    --> BREWNEST_ROUTER
     other systems --> REST API         --> BREWNEST_ROUTER
   ===================================================================================== */
USE ROLE BREWNEST_ADMIN;
USE WAREHOUSE BREWNEST_WH;
USE SCHEMA BREWNEST_DB.APP;


/* -------------------------------------------------------------------------------------
   STEP 1: PERMISSIONS FOR THE SUPPORT TEAM
   An agent runs with the permissions of the person who asks. So the team needs the agent
   AND everything behind it.
   ------------------------------------------------------------------------------------- */
GRANT USAGE  ON AGENT BREWNEST_DB.AGENTS.BREWNEST_ASSISTANT    TO ROLE BREWNEST_SUPPORT;
GRANT USAGE  ON PROCEDURE BREWNEST_DB.AGENTS.SAVE_NOTE(VARCHAR) TO ROLE BREWNEST_SUPPORT;
GRANT USAGE  ON FUNCTION  BREWNEST_DB.AGENTS.READ_NOTES()       TO ROLE BREWNEST_SUPPORT;
GRANT SELECT ON SEMANTIC VIEW BREWNEST_DB.APP.SHOP_ANALYTICS TO ROLE BREWNEST_SUPPORT;
GRANT SELECT ON VIEW  BREWNEST_DB.APP.ORDERS_PRICED          TO ROLE BREWNEST_SUPPORT;   -- shop_analytics reads these
GRANT SELECT ON TABLE BREWNEST_DB.APP.CUSTOMERS              TO ROLE BREWNEST_SUPPORT;   -- has emails! Lesson 21 hides them
GRANT SELECT ON TABLE BREWNEST_DB.APP.PRODUCTS               TO ROLE BREWNEST_SUPPORT;

-- Test as a real team member, without your other roles:
USE ROLE BREWNEST_SUPPORT;
USE SECONDARY ROLES NONE;
USE WAREHOUSE BREWNEST_WH;
CALL BREWNEST_DB.AGENTS.ASK_AGENT('BREWNEST_ASSISTANT!PRODUCTION', 'Which product brings the most revenue?');
-- Expected: an answer, and no row of kind "warning".
USE ROLE BREWNEST_ADMIN;
USE SECONDARY ROLES ALL;


/* -------------------------------------------------------------------------------------
   STEP 2: SNOWFLAKE COWORK, FOR THE TEAM
   Nothing to build. Open CoWork from Snowsight, choose the role BREWNEST_SUPPORT, choose
   "BrewNest Assistant" and ask a question.
   ------------------------------------------------------------------------------------- */


/* -------------------------------------------------------------------------------------
   STEP 3: A STREAMLIT APP, FOR CUSTOMERS
   A Streamlit app in Snowflake runs with the role that OWNS it. So we let the small
   BREWNEST_SUPPORT role own it, never the admin role.
   ------------------------------------------------------------------------------------- */
CREATE TABLE IF NOT EXISTS BREWNEST_DB.APP.FEEDBACK (
  QUESTION VARCHAR, ANSWER VARCHAR, IS_HELPFUL BOOLEAN,
  USER_NAME VARCHAR DEFAULT CURRENT_USER(), CREATED_AT TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP()
);
GRANT INSERT ON TABLE BREWNEST_DB.APP.FEEDBACK TO ROLE BREWNEST_SUPPORT;        -- write, but not read

-- Try the app on your own computer first. It is faster to repair there:
--   pip install -r python/requirements.txt
--   streamlit run app/streamlit_app.py

-- Then put it in Snowflake. Upload app/streamlit_app.py to this stage (Snowsight, as before):
CREATE STAGE IF NOT EXISTS BREWNEST_DB.APP.APP_STAGE ENCRYPTION = (TYPE = 'SNOWFLAKE_SSE');
GRANT READ ON STAGE BREWNEST_DB.APP.APP_STAGE TO ROLE BREWNEST_SUPPORT;
GRANT CREATE STREAMLIT ON SCHEMA BREWNEST_DB.APP TO ROLE BREWNEST_SUPPORT;
LIST @BREWNEST_DB.APP.APP_STAGE;                                                -- Expected: streamlit_app.py

-- Inside an app, CURRENT_USER() needs this permission. Without it, LOOK_UP_ORDER does not know
-- who is asking and finds no orders. That is the safe way to fail.
USE ROLE ACCOUNTADMIN;
GRANT READ SESSION ON ACCOUNT TO ROLE BREWNEST_SUPPORT;

USE ROLE BREWNEST_SUPPORT;
USE SCHEMA BREWNEST_DB.APP;
CREATE OR REPLACE STREAMLIT BREWNEST_DB.APP.BREWNEST_HELP_DESK
  FROM @BREWNEST_DB.APP.APP_STAGE
  MAIN_FILE = 'streamlit_app.py'
  QUERY_WAREHOUSE = BREWNEST_WH
  TITLE = 'BrewNest Help Desk';
-- Open it: Snowsight > Projects > Streamlit > BrewNest Help Desk. Ask:
--   "Can I still return order O-5001?"   and   "What is in order O-5003?" (must NOT be found)
-- If O-5003 is found, do not share the app. Check your row in USER_ACCESS.

USE ROLE BREWNEST_ADMIN;
SELECT * FROM BREWNEST_DB.APP.FEEDBACK ORDER BY CREATED_AT DESC;    -- your thumbs up and down


/* -------------------------------------------------------------------------------------
   STEP 4: THE REST API, FOR OTHER SYSTEMS
     python python/19_rest_api.py "My machine shows E-14."
   ------------------------------------------------------------------------------------- */
