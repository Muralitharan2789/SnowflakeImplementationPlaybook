/* =====================================================================================
   LESSON 05: CHOOSE AND READ DOCUMENTS
   Read first: 05-read-documents.md

     PDF, HTML, scanned image --> @DOC_STAGE --> AI_PARSE_DOCUMENT --> PARSED_DOCS
   ===================================================================================== */
USE ROLE BREWNEST_ADMIN;
USE WAREHOUSE BREWNEST_WH;
USE SCHEMA BREWNEST_DB.RAG;


/* -------------------------------------------------------------------------------------
   STEP 1: CREATE A STAGE AND UPLOAD THE FILES
   A stage is a folder inside Snowflake for files.
   ------------------------------------------------------------------------------------- */
CREATE STAGE IF NOT EXISTS BREWNEST_DB.RAG.DOC_STAGE
  DIRECTORY = (ENABLE = TRUE)                       -- keeps a list of files we can query
  ENCRYPTION = (TYPE = 'SNOWFLAKE_SSE');

-- NOW UPLOAD all 5 files from sample_data/docs (not unsafe_docs):
--   Snowsight: Ingestion > Add Data > Load files into a Stage > BREWNEST_DB.RAG.DOC_STAGE
-- Then continue.

ALTER STAGE BREWNEST_DB.RAG.DOC_STAGE REFRESH;
SELECT RELATIVE_PATH, SIZE FROM DIRECTORY(@BREWNEST_DB.RAG.DOC_STAGE) ORDER BY 1;
-- Expected: 5 files. Do not continue until you see them.


/* -------------------------------------------------------------------------------------
   STEP 2: COMPARE THE TWO MODES
     OCR     reads the characters only. Fine for simple text and scans.
     LAYOUT  also keeps headings and tables, as Markdown. Best for RAG.
   ------------------------------------------------------------------------------------- */
SELECT AI_PARSE_DOCUMENT(TO_FILE('@BREWNEST_DB.RAG.DOC_STAGE', 'returns_policy.pdf'), {'mode': 'OCR'}):content::STRING    AS OCR_TEXT,
       AI_PARSE_DOCUMENT(TO_FILE('@BREWNEST_DB.RAG.DOC_STAGE', 'returns_policy.pdf'), {'mode': 'LAYOUT'}):content::STRING AS LAYOUT_TEXT;
-- Click each cell. Find the returns table: LAYOUT should keep it as a table with | between columns.


/* -------------------------------------------------------------------------------------
   STEP 3: READ EVERY FILE INTO A TABLE
   You pay per page, so we save the result and never read the same file twice.
   ------------------------------------------------------------------------------------- */
CREATE TABLE IF NOT EXISTS BREWNEST_DB.RAG.PARSED_DOCS (
  SOURCE_FILE VARCHAR, DOC_TYPE VARCHAR, CONTENT VARCHAR, PARSED_AT TIMESTAMP_LTZ
);

INSERT INTO BREWNEST_DB.RAG.PARSED_DOCS
SELECT D.RELATIVE_PATH,
       CASE WHEN D.RELATIVE_PATH ILIKE '%returns%'  THEN 'policy'
            WHEN D.RELATIVE_PATH ILIKE '%warranty%' THEN 'warranty'
            ELSE 'help' END,
       AI_PARSE_DOCUMENT(TO_FILE('@BREWNEST_DB.RAG.DOC_STAGE', D.RELATIVE_PATH), {'mode': 'LAYOUT'}):content::STRING,
       CURRENT_TIMESTAMP()
FROM DIRECTORY(@BREWNEST_DB.RAG.DOC_STAGE) D
WHERE NOT EXISTS (SELECT 1 FROM BREWNEST_DB.RAG.PARSED_DOCS P WHERE P.SOURCE_FILE = D.RELATIVE_PATH);


/* -------------------------------------------------------------------------------------
   STEP 4: CHECK IT
   ------------------------------------------------------------------------------------- */
SELECT SOURCE_FILE, DOC_TYPE, LENGTH(CONTENT) AS CHARACTERS, LEFT(CONTENT, 150) AS BEGINNING
FROM BREWNEST_DB.RAG.PARSED_DOCS ORDER BY SOURCE_FILE;
-- Expected: 5 rows, and none with 0 characters.

SELECT CONTENT ILIKE '%24 months%' AS SCAN_WAS_READ FROM BREWNEST_DB.RAG.PARSED_DOCS WHERE SOURCE_FILE = 'warranty_card.png';
-- Expected: TRUE. The scanned picture is now text.

SELECT CONTENT ILIKE '%cookies%' AS STILL_HAS_WEBSITE_NOISE FROM BREWNEST_DB.RAG.PARSED_DOCS WHERE SOURCE_FILE = 'help_shipping.html';
-- If TRUE, the cookie banner is still in the text. Lesson 6 removes it.
