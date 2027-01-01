/* =====================================================================================
   LESSON 07: EMBEDDINGS AND VECTOR SEARCH
   Read first: 07-embeddings.md
   We build a small search engine by hand, so nothing is magic in Lesson 8.
   ===================================================================================== */
USE ROLE BREWNEST_ADMIN;
USE WAREHOUSE BREWNEST_WH;
USE SCHEMA BREWNEST_DB.RAG;


/* -------------------------------------------------------------------------------------
   STEP 1: TEXT BECOMES NUMBERS
   ------------------------------------------------------------------------------------- */
SELECT AI_EMBED('snowflake-arctic-embed-l-v2.0', 'My coffee machine is slow') AS EMBEDDING;
-- A list of 1,024 numbers. One number alone means nothing. The distance to other lists does.


/* -------------------------------------------------------------------------------------
   STEP 2: SIMILAR MEANING, DIFFERENT WORDS
   ------------------------------------------------------------------------------------- */
SELECT SENTENCE, ROUND(AI_SIMILARITY('How do I send my machine back?', SENTENCE), 3) AS SIMILARITY
FROM (SELECT COLUMN1 AS SENTENCE FROM VALUES
  ('You can return a product within 30 days.'),
  ('Descale the machine every three months.'),
  ('We deliver to all 50 US states.'))
ORDER BY SIMILARITY DESC;
-- Expected: the return sentence wins, although it does not contain the words "send back".


/* -------------------------------------------------------------------------------------
   STEP 3: EMBED EVERY CHUNK
   The chunks and the question MUST use the same embedding model.
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE TABLE BREWNEST_DB.RAG.CHUNK_VECTORS AS
SELECT CHUNK_ID, SOURCE_FILE, DOC_TYPE, TITLE, CHUNK_TEXT,
       AI_EMBED('snowflake-arctic-embed-l-v2.0', CHUNK_TEXT)::VECTOR(FLOAT, 1024) AS EMBEDDING
FROM BREWNEST_DB.RAG.DOC_CHUNKS;


/* -------------------------------------------------------------------------------------
   STEP 4: SEARCH BY HAND (KNN: compare the question with every chunk)
   ------------------------------------------------------------------------------------- */
SET Q = 'Water comes out very slowly, what should I do?';

WITH QUESTION AS (
  SELECT AI_EMBED('snowflake-arctic-embed-l-v2.0', $Q)::VECTOR(FLOAT, 1024) AS QV
)
SELECT C.TITLE, C.SOURCE_FILE,
       ROUND(VECTOR_COSINE_SIMILARITY(C.EMBEDDING, Q.QV), 3) AS COSINE_SIMILARITY,   -- higher is closer
       ROUND(VECTOR_L2_DISTANCE(C.EMBEDDING, Q.QV), 3)       AS L2_DISTANCE,         -- lower is closer
       ROUND(VECTOR_L1_DISTANCE(C.EMBEDDING, Q.QV), 3)       AS L1_DISTANCE          -- lower is closer
FROM BREWNEST_DB.RAG.CHUNK_VECTORS C CROSS JOIN QUESTION Q
ORDER BY COSINE_SIMILARITY DESC
LIMIT 5;
-- Expected: the E-27 chunk (low pump pressure) is near the top, although we never wrote "pressure".


/* -------------------------------------------------------------------------------------
   STEP 5: WHERE EMBEDDINGS ARE WEAK
   Codes and names have no "meaning". Look at how close the scores of the four codes are.
   ------------------------------------------------------------------------------------- */
WITH QUESTION AS (
  SELECT AI_EMBED('snowflake-arctic-embed-l-v2.0', 'E-31')::VECTOR(FLOAT, 1024) AS QV
)
SELECT C.TITLE, ROUND(VECTOR_COSINE_SIMILARITY(C.EMBEDDING, Q.QV), 3) AS COSINE_SIMILARITY,
       CONTAINS(C.CHUNK_TEXT, 'E-31') AS HAS_THE_EXACT_CODE
FROM BREWNEST_DB.RAG.CHUNK_VECTORS C CROSS JOIN QUESTION Q
ORDER BY COSINE_SIMILARITY DESC
LIMIT 5;
-- A keyword search is certain here. Lesson 8 uses both kinds together ("hybrid search").
