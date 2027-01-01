# Lesson 10: Improve and measure RAG

**You will build:** a test for the search, a safer answer chain, and a judge for the answers.
**File:** [10-improve-and-measure.sql](10-improve-and-measure.sql) · **Time:** about 45 minutes · **Edition:** any

## Why

You show the assistant to the support lead. The first five answers are good. The sixth recommends a
machine with great confidence, and no document says so. "How often does this happen?" they ask. You need a
number, not a feeling.

## See it

### Four typical RAG problems

| Problem | What happens | What helps |
|---|---|---|
| **Wrong chunks** | The right text was not found | Better chunks, hybrid search, reranking, filters |
| **Context poisoning** | A wrong or old text was found, and the model believes it | Clean sources (Lesson 20), filters |
| **Lost in the middle** | With many chunks, the model overlooks those in the middle | Fewer chunks, best chunk at the end |
| **Hallucination** | The answer is not in the documents, so the model invents one | A clear rule for "I do not know" |

### Two groups of measurements

```
 question --> [ SEARCH ] --> chunks --> [ MODEL ] --> answer
                  |                                     |
          hit rate, precision@k,               faithfulness, relevancy,
          recall@k, time                       time
```

**Example:** a question has 2 correct chunks in the collection. You ask for 4 results and find 1 of them.

- **Hit** = yes, because at least one is correct.
- **Precision@4** = 1 of 4 = 25%. Low precision means the model reads a lot of noise.
- **Recall@4** = 1 of 2 = 50%. Low recall means the model misses facts.

Always measure the search first. It is cheap, exact, and explains most bad answers.

Other names for the same ideas: **context relevancy** asks if the found chunks are about the question
(close to precision). **Context recall** is recall. **Answer correctness** compares the answer with a
known good answer, the **ground truth**. You need ground truth for correctness and recall, but not for
faithfulness or relevancy. Lesson 22 uses ground truth for the whole agent.

### How a reranker scores

Vector search turns the question and each chunk into numbers **separately**, then compares them. That is
fast, so it can look at every chunk. A reranker of the **cross-encoder** kind reads the question and one
chunk **together** and gives a relevance score. It understands more, but it is slow, so it only checks
the best few candidates from the first search.

Cortex Search reranks by default. Snowflake says turning it off saves about 100 to 300 ms per query, but
the answers can get worse. Use `"scoring_config": {"reranker": "none"}` to turn it off, and decide with
the numbers from STEP 2, not by feeling.

## Build it

Run [10-improve-and-measure.sql](10-improve-and-measure.sql):

1. Create ten **test questions** with a phrase the correct chunk must contain.
2. **Score the search** with different values of K, and with and without reranking.
3. Create the **better chain**: grounding rule, filter, order, evidence.
4. Let a stronger model **judge** five answers.

## Check it

- STEP 1: the "fair test" query returns no rows.
- STEP 2: recall goes up and precision goes down when K grows.
- STEP 3: the "family of five" question now returns *I cannot find this in our help documents.*

Write your own numbers down here. You will use them as a baseline when you change something:

| Setting | Hit rate | Precision | Recall | Time (ms) |
|---|---|---|---|---|
| K=1, reranker on | | | | |
| K=3, reranker on | | | | |
| K=3, reranker off | | | | |
| K=8, reranker on | | | | |

## Common mistakes

| Mistake | Fix |
|---|---|
| Changing three things at once | Change one, measure, then the next |
| Testing only easy questions | Add codes, spelling mistakes, and questions with no answer |
| Trusting the judge completely | Read a few scores yourself, especially low ones |

## Quiz

1. Hit rate is 100%, but answers are often wrong. Is the search or the model the likely problem?
2. An answer is completely true, but does not answer the question. Which score is low?

<details><summary>Answers</summary>

1. More likely the model step: the prompt, too many chunks, or the order. The search did find the text.
2. Relevancy. Faithfulness can still be 5.
</details>

**Part B is complete.** The assistant can read. In Part C it learns to act.

**Next:** [Lesson 11: Ask data in English](../part-c-agents/11-ask-data.md)
