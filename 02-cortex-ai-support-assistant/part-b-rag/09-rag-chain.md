# Lesson 9: Build the RAG chain

**You will build:** a procedure that answers questions from BrewNest's documents, then the same thing in
LangChain.
**Files:** [09-rag-chain.sql](09-rag-chain.sql), optional [09_rag_langchain.py](../python/09_rag_langchain.py)
**Time:** about 40 minutes · **Edition:** any

## Why

Search returns pieces of text. A customer wants an answer. The missing part is small: put the pieces and
the question into a prompt, and let the model write. This is the moment where BrewNest's assistant speaks
for the first time.

## See it

```
 question --> [1 RETRIEVER] --> [2 PROMPT] --> [3 MODEL] --> [4 PARSER] --> {answer, sources}
              Cortex Search     template       AI_COMPLETE    fixed shape
```

| Part | Job | If it is bad |
|---|---|---|
| Retriever | Find the right chunks | The model never sees the answer |
| Prompt | Rules, documents, question | The model uses its own memory |
| Model | Write the answer | Unclear or too long |
| Parser | Return a fixed shape | Your app breaks |

When an answer is wrong, check the parts in this order. Most RAG problems are in part 1.

### By hand, or with a framework?

**LangChain** is a popular Python library with ready-made parts that you connect with `|`. It is useful
when you change models often or already use Python. The SQL and Python procedure has fewer moving parts
and keeps everything inside Snowflake. Learn it by hand first; then the framework is easy to read.

## Build it

1. In [09-rag-chain.sql](09-rag-chain.sql), run **STEP 1** and read the four numbered comments.
2. Run the three questions in **STEP 2**.
3. Run **STEP 3**: a question that the documents cannot answer.
4. **Optional, LangChain on your computer:** follow
   [python/00_service_user.sql](../python/00_service_user.sql) to create a login for programs, then:
   ```
   pip install -r python/requirements.txt
   python python/09_rag_langchain.py "How long is the warranty on a grinder?"
   ```

## Check it

| Question | The answer must contain | Source |
|---|---|---|
| E-27, what first? | Descale | `help_error_codes.html` |
| Opened machine, can I return it? | 30 days, 10% | `returns_policy.pdf` |
| Grinder warranty? | 12 months | `warranty_card.png` |

## Common mistakes

| Mistake | Fix |
|---|---|
| Building SQL text with the question inside it | Send it with `?`. Quotes in a question must not break, or change, your SQL |
| Sending 20 chunks "to be safe" | Cost goes up and quality often goes down. Start with 3 to 5 |
| Your personal password in a Python file | Use the service user and an environment variable |

## Quiz

1. The answer is wrong. What do you look at first?
2. What does the parser protect?

<details><summary>Answers</summary>

1. The retrieved chunks. If the right text is not there, no prompt can help.
2. The program that uses the answer. It always gets the same fields.
</details>

**Next:** [Lesson 10: Improve and measure RAG](10-improve-and-measure.md)
