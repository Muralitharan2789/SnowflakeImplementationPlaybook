/* =====================================================================================
   LESSON 25: ONE POSSIBLE SOLUTION
   Try it yourself first. Your version can be different and still be right.
   ===================================================================================== */
USE ROLE BREWNEST_ADMIN;
USE WAREHOUSE BREWNEST_WH;
USE SCHEMA BREWNEST_DB.FINAL;

/* TASK 1: chunks by heading, with the title inside the text */
CREATE OR REPLACE TABLE BREWNEST_DB.FINAL.HR_CHUNKS CHANGE_TRACKING = TRUE AS
SELECT D.DOC_ID || '#' || C.INDEX AS CHUNK_ID, D.TITLE,
       D.TITLE || COALESCE(' / ' || C.VALUE:headers:header_2::STRING, '') || '\n' || C.VALUE:chunk::STRING AS CHUNK_TEXT
FROM BREWNEST_DB.FINAL.HR_DOCS D,
     LATERAL FLATTEN(SNOWFLAKE.CORTEX.SPLIT_TEXT_MARKDOWN_HEADER(
       D.CONTENT, OBJECT_CONSTRUCT('#', 'header_1', '##', 'header_2'), 1000, 100)) C;

CREATE OR REPLACE CORTEX SEARCH SERVICE BREWNEST_DB.FINAL.HR_SEARCH
  ON CHUNK_TEXT PRIMARY KEY (CHUNK_ID) ATTRIBUTES TITLE
  WAREHOUSE = BREWNEST_WH TARGET_LAG = '1 day'
  AS SELECT CHUNK_ID, CHUNK_TEXT, TITLE FROM BREWNEST_DB.FINAL.HR_CHUNKS;

/* TASK 2: no input, so nobody can ask for another person */
CREATE OR REPLACE FUNCTION BREWNEST_DB.FINAL.MY_HOLIDAY()
RETURNS VARCHAR
AS
$$
  SELECT COALESCE(MAX(TO_JSON(OBJECT_CONSTRUCT(
           'days_per_year', IFF(CONTRACT = 'FULL_TIME', 25, 15), 'days_used', DAYS_USED,
           'days_left',     IFF(CONTRACT = 'FULL_TIME', 25, 15) - DAYS_USED))),
         '{"error": "You are not in the staff list. Please ask HR."}')
  FROM BREWNEST_DB.FINAL.STAFF WHERE USER_NAME = CURRENT_USER()
$$;

/* TASK 3: the agent */
CREATE OR REPLACE AGENT BREWNEST_DB.FINAL.STAFF_GUIDE
  COMMENT = 'Answers staff questions about HR rules'
  FROM SPECIFICATION
$$
models:
  orchestration: auto
orchestration:
  budget: {seconds: 60, tokens: 30000}
instructions:
  orchestration: "For rules, use search_hr_rules. For the user's own holiday balance, use my_holiday. You can only see the balance of the current user. If the tools have no answer, say that you do not know and that HR can help."
  response: "Three short sentences at most."
tools:
  - tool_spec:
      type: cortex_search
      name: search_hr_rules
      description: "Searches HR rules: holiday, working from home, expenses, sick leave."
  - tool_spec:
      type: generic
      name: my_holiday
      description: "Returns used and remaining holiday days of the current user. It cannot show other people."
      input_schema:
        type: object
        properties: {}
tool_resources:
  search_hr_rules:
    search_service: BREWNEST_DB.FINAL.HR_SEARCH
    max_results: 3
    title_column: TITLE
    id_column: CHUNK_ID
  my_holiday:
    type: function
    identifier: BREWNEST_DB.FINAL.MY_HOLIDAY
    execution_environment: {type: warehouse, warehouse: BREWNEST_WH}
$$;

/* TASK 4: name the good version, so you can always come back to it */
ALTER AGENT BREWNEST_DB.FINAL.STAFF_GUIDE MODIFY VERSION VERSION$1 SET ALIAS = PRODUCTION;
