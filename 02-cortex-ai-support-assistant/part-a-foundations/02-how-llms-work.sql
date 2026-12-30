/* =====================================================================================
   LESSON 02: HOW GENERATIVE AI AND LANGUAGE MODELS WORK
   Read first: 02-how-llms-work.md
   Four small experiments: tokens, next-word guessing, comparing models, hallucination.
   ===================================================================================== */
USE ROLE BREWNEST_ADMIN;
USE WAREHOUSE BREWNEST_WH;
USE SCHEMA BREWNEST_DB.APP;


/* -------------------------------------------------------------------------------------
   STEP 1: COUNT TOKENS
   A model does not read words. It reads tokens (pieces of words), and you pay per token.
   ------------------------------------------------------------------------------------- */
SELECT TEXT_SAMPLE,
       LENGTH(TEXT_SAMPLE)                                             AS CHARACTERS,
       ARRAY_SIZE(SPLIT(TEXT_SAMPLE, ' '))                             AS WORDS,
       AI_COUNT_TOKENS('ai_complete', 'claude-haiku-4-5', TEXT_SAMPLE) AS TOKENS
FROM (SELECT COLUMN1 AS TEXT_SAMPLE FROM VALUES
  ('coffee'),
  ('My machine shows an error.'),
  ('antidisestablishmentarianism'),
  ('O-5001 / E-27 / $249.00'));
-- Look at the last two rows. Rare words and codes need more tokens than their word count suggests.


/* -------------------------------------------------------------------------------------
   STEP 2: SEE THE GUESSING
   A model writes by choosing the next token again and again. With temperature 1 it is free
   to choose less likely words. Run this twice and compare.
   ------------------------------------------------------------------------------------- */
SELECT AI_COMPLETE(
         model            => 'claude-haiku-4-5',
         prompt           => 'Finish this sentence with 5 to 10 words, and return only the ending: The best thing about morning coffee is',
         model_parameters => {'temperature': 1, 'max_tokens': 40}
       ) AS ENDING;


/* -------------------------------------------------------------------------------------
   STEP 3: COMPARE MODELS
   Same question, three models. Compare the wording, not only the facts.
   Then open Query Profile or Query History to compare how long each call took.
   If a model is not available to you, delete its line.
   ------------------------------------------------------------------------------------- */
SET QUESTION = 'A customer says: my coffee machine is slow and the display shows an error. Reply in two sentences.';

SELECT 'claude-haiku-4-5' AS MODEL, AI_COMPLETE('claude-haiku-4-5',  $QUESTION) AS ANSWER
UNION ALL
SELECT 'claude-sonnet-4-6',         AI_COMPLETE('claude-sonnet-4-6', $QUESTION)
UNION ALL
SELECT 'llama3.3-70b',              AI_COMPLETE('llama3.3-70b',      $QUESTION);


/* -------------------------------------------------------------------------------------
   STEP 4: SEE THE PROBLEM WE WILL SOLVE
   The model has never read the BrewNest returns policy. It will guess, ask, or refuse.
   ------------------------------------------------------------------------------------- */
SELECT AI_COMPLETE('claude-haiku-4-5',
  'How many days do I have to return an opened BrewNest coffee machine, and what is the restocking fee? Answer in one sentence.') AS NO_CONTEXT;

-- Now we paste the rule into the prompt. This is the whole idea behind Part B (RAG).
SELECT AI_COMPLETE('claude-haiku-4-5',
  'Use only this policy: "Coffee machines: 30 days from delivery. 10% restocking fee if opened." '
  || 'Question: How many days do I have to return an opened BrewNest coffee machine, and what is the restocking fee? Answer in one sentence.') AS WITH_CONTEXT;
-- Expected: the second answer says 30 days and 10%.
