/* =====================================================================================
   LESSON 09: BUILD THE RAG CHAIN
   Read first: 09-rag-chain.md

     question --> RETRIEVER --> PROMPT --> MODEL --> PARSER --> answer + sources
   ===================================================================================== */
USE ROLE BREWNEST_ADMIN;
USE WAREHOUSE BREWNEST_WH;
USE SCHEMA BREWNEST_DB.RAG;


/* -------------------------------------------------------------------------------------
   STEP 1: THE FOUR PARTS IN ONE PROCEDURE
   A stored procedure is a small program that lives inside Snowflake. This one is Python.
   Read the four numbered comments: each one is a part of the chain.
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE PROCEDURE BREWNEST_DB.RAG.ASK_DOCS(QUESTION VARCHAR)
RETURNS VARIANT
LANGUAGE PYTHON
RUNTIME_VERSION = '3.11'
PACKAGES = ('snowflake-snowpark-python', 'snowflake.core')
HANDLER = 'run'
AS
$$
import json
from snowflake.core import Root

PROMPT = """You are the BrewNest support assistant.
Answer the question in at most three sentences, using only the documents below.

DOCUMENTS
{documents}

QUESTION
{question}"""

def run(session, question):
    # 1. RETRIEVER: find the best chunks
    service = (Root(session).databases["BREWNEST_DB"].schemas["RAG"]
               .cortex_search_services["HELP_SEARCH"])
    response = service.search(query=question, columns=["CHUNK_TEXT", "SOURCE_FILE", "TITLE"], limit=4)
    chunks = json.loads(response.to_json())["results"]

    # 2. PROMPT: put the chunks and the question into the template
    documents = "\n\n".join(f"[{c['SOURCE_FILE']}]\n{c['CHUNK_TEXT']}" for c in chunks)
    prompt = PROMPT.format(documents=documents, question=question)

    # 3. MODEL: write the answer. The ? sends the text safely, whatever quotes it contains
    raw = session.sql("SELECT AI_COMPLETE('claude-haiku-4-5', ?)", params=[prompt]).collect()[0][0]

    # 4. PARSER: return a fixed shape that other programs can use
    return {"answer": raw.strip(), "sources": sorted({c["SOURCE_FILE"] for c in chunks})}
$$;


/* -------------------------------------------------------------------------------------
   STEP 2: CHECK IT
   ------------------------------------------------------------------------------------- */
CALL BREWNEST_DB.RAG.ASK_DOCS('My machine shows E-27. What should I do first?');
-- Expected: run a descaling cycle. Source: help_error_codes.html

CALL BREWNEST_DB.RAG.ASK_DOCS('I opened my coffee machine. Can I still return it, and is there a fee?');
-- Expected: yes, within 30 days of delivery, with a 10% restocking fee. Source: returns_policy.pdf

CALL BREWNEST_DB.RAG.ASK_DOCS('How long is the warranty on a grinder?');
-- Expected: 12 months. Source: warranty_card.png. The answer comes from a scanned picture!


/* -------------------------------------------------------------------------------------
   STEP 3: FIND THE WEAK POINT
   The documents say nothing about this. Does the model admit it?
   ------------------------------------------------------------------------------------- */
CALL BREWNEST_DB.RAG.ASK_DOCS('Which BrewNest machine is best for a family of five?');
-- It may invent a recommendation. We fix that in Lesson 10.
