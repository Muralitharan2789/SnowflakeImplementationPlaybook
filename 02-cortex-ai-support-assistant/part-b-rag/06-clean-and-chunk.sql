/* =====================================================================================
   LESSON 06: CLEAN AND CHUNK
   Read first: 06-clean-and-chunk.md

     PARSED_DOCS --> CLEAN_DOCS --> compare 3 ways to cut --> DOC_CHUNKS
   ===================================================================================== */
USE ROLE BREWNEST_ADMIN;
USE WAREHOUSE BREWNEST_WH;
USE SCHEMA BREWNEST_DB.RAG;


/* -------------------------------------------------------------------------------------
   STEP 1: REMOVE THE NOISE
   Cookie banners, menus and page headers repeat in every file. If they stay, the search
   finds them again and again. [^\n]* means "everything up to the end of this line".
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE TABLE BREWNEST_DB.RAG.CLEAN_DOCS AS
SELECT SOURCE_FILE, DOC_TYPE,
       TRIM(REGEXP_REPLACE(
              REGEXP_REPLACE(CONTENT,
                '(We use cookies[^\n]*)|(Home[^\n]*Help Centre[^\n]*Basket[^\n]*)|(© BrewNest[^\n]*)|(BrewNest[^\n]*Returns Policy[^\n]*Version[^\n]*)|(Internal reference RP-32[^\n]*)',
                ''),
              '\n{3,}', '\n\n')) AS CONTENT           -- then close the empty gaps
FROM BREWNEST_DB.RAG.PARSED_DOCS;

SELECT P.SOURCE_FILE, LENGTH(P.CONTENT) AS BEFORE_CLEANING, LENGTH(C.CONTENT) AS AFTER_CLEANING
FROM BREWNEST_DB.RAG.PARSED_DOCS P JOIN BREWNEST_DB.RAG.CLEAN_DOCS C USING (SOURCE_FILE) ORDER BY 1;

SELECT SOURCE_FILE, CONTENT FROM BREWNEST_DB.RAG.CLEAN_DOCS ORDER BY 1;
-- READ this result. Cleaning can delete too much. Check that the returns table is still there.


/* -------------------------------------------------------------------------------------
   STEP 2: CUT BY SIZE
   Simple and works for any text. It tries to cut at paragraphs, then lines, then words.
   Size and overlap are counted in characters.
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE TEMPORARY TABLE BREWNEST_DB.RAG.CHUNKS_BY_SIZE AS
SELECT D.SOURCE_FILE, C.INDEX AS CHUNK_NO, C.VALUE::STRING AS CHUNK_TEXT
FROM BREWNEST_DB.RAG.CLEAN_DOCS D,
     LATERAL FLATTEN(SNOWFLAKE.CORTEX.SPLIT_TEXT_RECURSIVE_CHARACTER(D.CONTENT, 'markdown', 300, 50)) C;


/* -------------------------------------------------------------------------------------
   STEP 3: CUT BY HEADING
   Each section stays together, and we keep the headings. Best for policies and guides.
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE TEMPORARY TABLE BREWNEST_DB.RAG.CHUNKS_BY_HEADING AS
SELECT D.SOURCE_FILE, C.INDEX AS CHUNK_NO,
       C.VALUE:chunk::STRING            AS CHUNK_TEXT,
       C.VALUE:headers:header_1::STRING AS HEADER_1,
       C.VALUE:headers:header_2::STRING AS HEADER_2
FROM BREWNEST_DB.RAG.CLEAN_DOCS D,
     LATERAL FLATTEN(SNOWFLAKE.CORTEX.SPLIT_TEXT_MARKDOWN_HEADER(
       D.CONTENT, OBJECT_CONSTRUCT('#', 'header_1', '##', 'header_2'), 1200, 100)) C;


/* -------------------------------------------------------------------------------------
   STEP 4: COMPARE
   ------------------------------------------------------------------------------------- */
SELECT 'by size 300' AS METHOD, COUNT(*) AS CHUNKS, ROUND(AVG(LENGTH(CHUNK_TEXT))) AS AVG_LENGTH FROM BREWNEST_DB.RAG.CHUNKS_BY_SIZE
UNION ALL
SELECT 'by heading', COUNT(*), ROUND(AVG(LENGTH(CHUNK_TEXT))) FROM BREWNEST_DB.RAG.CHUNKS_BY_HEADING;

-- The real test: is the whole returns table in ONE chunk?
SELECT 'by size 300' AS METHOD, COUNT_IF(CHUNK_TEXT ILIKE '%Coffee machines%' AND CHUNK_TEXT ILIKE '%Not returnable%') AS COMPLETE_TABLE_CHUNKS
FROM BREWNEST_DB.RAG.CHUNKS_BY_SIZE WHERE SOURCE_FILE = 'returns_policy.pdf'
UNION ALL
SELECT 'by heading', COUNT_IF(CHUNK_TEXT ILIKE '%Coffee machines%' AND CHUNK_TEXT ILIKE '%Not returnable%')
FROM BREWNEST_DB.RAG.CHUNKS_BY_HEADING WHERE SOURCE_FILE = 'returns_policy.pdf';
-- Expected: "by heading" keeps the table complete. Small sizes usually cut it.


/* -------------------------------------------------------------------------------------
   STEP 5: SAVE THE CHUNKS WE WILL USE
   Two small additions make a big difference:
     1. The heading goes INTO the text. "Run a full descaling cycle" means little alone;
        "E-27: Low pump pressure" above it makes it findable.
     2. Each chunk has a stable ID and its source, so an answer can show where it came from.
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE TABLE BREWNEST_DB.RAG.DOC_CHUNKS (
  CHUNK_ID VARCHAR, SOURCE_FILE VARCHAR, DOC_TYPE VARCHAR, TITLE VARCHAR, CHUNK_NO NUMBER, CHUNK_TEXT VARCHAR
) CHANGE_TRACKING = TRUE;                             -- lets the search service (Lesson 8) load only changes

INSERT INTO BREWNEST_DB.RAG.DOC_CHUNKS
SELECT H.SOURCE_FILE || '#' || H.CHUNK_NO,
       H.SOURCE_FILE, D.DOC_TYPE,
       COALESCE(H.HEADER_2, H.HEADER_1, H.SOURCE_FILE),
       H.CHUNK_NO,
       COALESCE(H.HEADER_1 || '\n', '') || COALESCE(H.HEADER_2 || '\n', '') || H.CHUNK_TEXT
FROM BREWNEST_DB.RAG.CHUNKS_BY_HEADING H
JOIN BREWNEST_DB.RAG.CLEAN_DOCS D USING (SOURCE_FILE);

SELECT CHUNK_ID, TITLE, LENGTH(CHUNK_TEXT) AS CHARACTERS, CHUNK_TEXT FROM BREWNEST_DB.RAG.DOC_CHUNKS ORDER BY SOURCE_FILE, CHUNK_NO;


/* -------------------------------------------------------------------------------------
   STEP 6: TWO WAYS TO GIVE THE MODEL MORE AROUND A SMALL CHUNK
   Both use normal SQL.
   ------------------------------------------------------------------------------------- */
-- Windowed: return the chunk together with its neighbours.
SELECT CHUNK_ID,
       COALESCE(LAG(CHUNK_TEXT)  OVER (PARTITION BY SOURCE_FILE ORDER BY CHUNK_NO), '') || '\n---\n' ||
       CHUNK_TEXT || '\n---\n' ||
       COALESCE(LEAD(CHUNK_TEXT) OVER (PARTITION BY SOURCE_FILE ORDER BY CHUNK_NO), '') AS WITH_NEIGHBOURS
FROM BREWNEST_DB.RAG.DOC_CHUNKS WHERE SOURCE_FILE = 'help_error_codes.html' ORDER BY CHUNK_NO;

-- Parent document: search small pieces, but give the model the full document they came from.
SELECT S.CHUNK_TEXT AS SMALL_PIECE_WE_FOUND, D.CONTENT AS FULL_TEXT_WE_SEND
FROM BREWNEST_DB.RAG.CHUNKS_BY_SIZE S JOIN BREWNEST_DB.RAG.CLEAN_DOCS D USING (SOURCE_FILE)
WHERE S.CHUNK_TEXT ILIKE '%vinegar%' LIMIT 1;


/* -------------------------------------------------------------------------------------
   STEP 7: SOMETIMES YOU NEED FIELDS, NOT CHUNKS
   AI_EXTRACT answers fixed questions about a file and returns JSON.
   ------------------------------------------------------------------------------------- */
SELECT AI_EXTRACT(
         file           => TO_FILE('@BREWNEST_DB.RAG.DOC_STAGE', 'warranty_card.png'),
         responseFormat => {
           'machine_months':   'How many months is the warranty for coffee machines? Return only the number.',
           'grinder_months':   'How many months is the warranty for grinders? Return only the number.',
           'accessory_months': 'How many months is the warranty for accessories? Return only the number.',
           'claim_email':      'Which email address is used for warranty claims?'
         }):response AS WARRANTY_FIELDS;
-- Expected: 24, 12, 6 and warranty@brewnest.example
