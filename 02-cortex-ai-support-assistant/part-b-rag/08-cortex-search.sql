/* =====================================================================================
   LESSON 08: CORTEX SEARCH
   Read first: 08-cortex-search.md

     DOC_CHUNKS --> HELP_SEARCH (keywords + meaning + reranking) --> best chunks
   ===================================================================================== */
USE ROLE BREWNEST_ADMIN;
USE WAREHOUSE BREWNEST_WH;
USE SCHEMA BREWNEST_DB.RAG;


/* -------------------------------------------------------------------------------------
   STEP 1: CREATE THE SEARCH SERVICE
     ON            the text column we search in
     PRIMARY KEY   a stable ID per row, so only changed rows are loaded again (must be text)
     ATTRIBUTES    columns we want to filter on
     TARGET_LAG    how old the index may be. Shorter means fresher, and more expensive
   Snowflake creates the embeddings for us. This statement can take a few minutes.
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE CORTEX SEARCH SERVICE BREWNEST_DB.RAG.HELP_SEARCH
  ON CHUNK_TEXT
  PRIMARY KEY (CHUNK_ID)
  ATTRIBUTES DOC_TYPE, SOURCE_FILE
  WAREHOUSE = BREWNEST_WH
  TARGET_LAG = '1 day'
  EMBEDDING_MODEL = 'snowflake-arctic-embed-l-v2.0'
AS
  SELECT CHUNK_ID, CHUNK_TEXT, TITLE, DOC_TYPE, SOURCE_FILE
  FROM BREWNEST_DB.RAG.DOC_CHUNKS;

GRANT USAGE ON CORTEX SEARCH SERVICE BREWNEST_DB.RAG.HELP_SEARCH TO ROLE BREWNEST_SUPPORT;


/* -------------------------------------------------------------------------------------
   STEP 2: SEARCH
   SEARCH_PREVIEW is for testing in SQL. Its second argument is one JSON text.
   FLATTEN turns the list of results into rows.
   ------------------------------------------------------------------------------------- */
SELECT R.INDEX + 1 AS POSITION, R.VALUE:TITLE::STRING AS TITLE, R.VALUE:SOURCE_FILE::STRING AS SOURCE_FILE,
       R.VALUE:CHUNK_TEXT::STRING AS CHUNK_TEXT
FROM TABLE(FLATTEN(PARSE_JSON(SNOWFLAKE.CORTEX.SEARCH_PREVIEW(
  'BREWNEST_DB.RAG.HELP_SEARCH',
  '{"query": "water comes out very slowly", "columns": ["TITLE", "SOURCE_FILE", "CHUNK_TEXT"], "limit": 3}'
)):results)) R;
-- Expected: the E-27 section is near the top.

-- The exact code that was hard for embeddings in Lesson 7:
SELECT R.INDEX + 1 AS POSITION, R.VALUE:TITLE::STRING AS TITLE
FROM TABLE(FLATTEN(PARSE_JSON(SNOWFLAKE.CORTEX.SEARCH_PREVIEW(
  'BREWNEST_DB.RAG.HELP_SEARCH',
  '{"query": "E-31", "columns": ["TITLE"], "limit": 3}'
)):results)) R;
-- Expected: E-31 is first.


/* -------------------------------------------------------------------------------------
   STEP 3: FILTER
   A filter removes documents BEFORE ranking. Use it when you already know the type.
   ------------------------------------------------------------------------------------- */
SELECT R.VALUE:TITLE::STRING AS TITLE, R.VALUE:DOC_TYPE::STRING AS DOC_TYPE
FROM TABLE(FLATTEN(PARSE_JSON(SNOWFLAKE.CORTEX.SEARCH_PREVIEW(
  'BREWNEST_DB.RAG.HELP_SEARCH',
  '{"query": "how long do I have", "columns": ["TITLE", "DOC_TYPE"],
    "filter": {"@eq": {"DOC_TYPE": "policy"}}, "limit": 5}'
)):results)) R;
-- Expected: every row has DOC_TYPE = policy.


/* -------------------------------------------------------------------------------------
   STEP 4: SEE THE EFFECT OF RERANKING
   By default a second model reads the best matches again and puts them in a better order.
   Turn it off and compare the order.
   ------------------------------------------------------------------------------------- */
SELECT R.INDEX + 1 AS POSITION, R.VALUE:TITLE::STRING AS TITLE
FROM TABLE(FLATTEN(PARSE_JSON(SNOWFLAKE.CORTEX.SEARCH_PREVIEW(
  'BREWNEST_DB.RAG.HELP_SEARCH',
  '{"query": "can I give back a present", "columns": ["TITLE"], "limit": 5, "scoring_config": {"reranker": "none"}}'
)):results)) R;

SELECT R.INDEX + 1 AS POSITION, R.VALUE:TITLE::STRING AS TITLE
FROM TABLE(FLATTEN(PARSE_JSON(SNOWFLAKE.CORTEX.SEARCH_PREVIEW(
  'BREWNEST_DB.RAG.HELP_SEARCH',
  '{"query": "can I give back a present", "columns": ["TITLE"], "limit": 5}'
)):results)) R;


/* -------------------------------------------------------------------------------------
   STEP 5: CHANGE A DOCUMENT AND REFRESH
   ------------------------------------------------------------------------------------- */
INSERT INTO BREWNEST_DB.RAG.DOC_CHUNKS VALUES
  ('faq#oat-milk', 'faq.txt', 'help', 'Oat milk', 0,
   'Oat milk\nThe Milk Frother works with oat milk. Choose a "barista" oat milk for better foam.');

ALTER CORTEX SEARCH SERVICE BREWNEST_DB.RAG.HELP_SEARCH REFRESH;      -- do not wait for the daily update

SELECT R.VALUE:TITLE::STRING AS TITLE, R.VALUE:CHUNK_TEXT::STRING AS CHUNK_TEXT
FROM TABLE(FLATTEN(PARSE_JSON(SNOWFLAKE.CORTEX.SEARCH_PREVIEW(
  'BREWNEST_DB.RAG.HELP_SEARCH',
  '{"query": "plant based milk", "columns": ["TITLE", "CHUNK_TEXT"], "limit": 1}'
)):results)) R;
-- Expected: the oat milk text. If not, wait a minute and run the search again.


/* -------------------------------------------------------------------------------------
   STEP 6: LOOK INSIDE, AND STOP PAYING
   ------------------------------------------------------------------------------------- */
SHOW CORTEX SEARCH SERVICES IN SCHEMA BREWNEST_DB.RAG;            -- status, number of rows, last refresh

SELECT * FROM TABLE(CORTEX_SEARCH_DATA_SCAN(SERVICE_NAME => 'BREWNEST_DB.RAG.HELP_SEARCH')) LIMIT 5;

-- A search service costs money while it is ready to answer, even if nobody asks.
-- Taking a break for some days? Switch it off, and on again later:
-- ALTER CORTEX SEARCH SERVICE HELP_SEARCH SUSPEND;
-- ALTER CORTEX SEARCH SERVICE HELP_SEARCH RESUME;
