# Lesson 02: Build an AI support assistant with Snowflake Cortex

A step-by-step course for beginners. In 25 short lessons you build one real project: an AI assistant for
**BrewNest**, an invented online shop for coffee machines. You start with one question to a model. You
finish with a team of agents that reads documents, checks orders, asks the database, works with outside
apps, and can be tested, released and monitored.

**You need:** basic SQL (`SELECT`, `JOIN`, `INSERT`). No AI knowledge, and almost no Python.

> **Status: tested end to end on 31 December 2026** in an Enterprise account (AWS ap-northeast-1, with
> cross-region inference). Lessons 1 to 25 were run in order, and the results were compared with every
> `Expected:` line. Python files 05, 09, 16 and 19, the Streamlit app logic, `release.py` and both
> evaluation files were run against the same account. **Not run:** Lesson 17 needs your own GitHub
> OAuth app and a browser login (its SQL matches the current documentation), the paid optimisation in
> Lesson 23 STEP 4, the Claude connection in Lesson 16 STEP 4, and `99_cleanup.sql`. Model answers vary,
> so compare meaning, not exact words. Snowflake AI features change quickly: if a statement fails,
> compare it with the current documentation.

## What you will build

```
                       CoWork (staff)      Streamlit app      Claude, Cursor, scripts
                              |                  |                     |
                              |                  |                [MCP server]
                              v                  v                     v
                     BREWNEST_ASSISTANT        BREWNEST_ROUTER (front desk)
                        staff agent             |          |            |
                              |               ORDERS    SUPPORT     WARRANTY
                              |               agent      agent        agent
          +----------+--------+-------+---------+----------+------------+
          v          v                v                    v
    Cortex Search  Semantic view   SQL tools           Python tools
    (documents)    (sales data)    (order, warranty)   (return window)
          ^          ^                ^
   PDF, web pages,   |                |
   scanned card      +---- customers, products, orders, tickets

   Around it: versions, evaluation, masking, guardrails, monitoring, budget
```

## Learning path

Do the lessons in order. Every lesson has the same parts: **why → see it → build it → check it → common
mistakes → quiz**. Open the guide (`.md`) first, then run the SQL file with the same number in Snowsight.

| # | Lesson | Edition / needs |
|---|---|---|
| | **Part A: Foundations** | |
| 1 | [Setup and cost safety](part-a-foundations/01-setup.md) | `ACCOUNTADMIN` once |
| 2 | [How generative AI and language models work](part-a-foundations/02-how-llms-work.md) | |
| 3 | [Call and control a model](part-a-foundations/03-control-a-model.md) | |
| 4 | [Use AI on table rows](part-a-foundations/04-ai-on-rows.md) | |
| | **Part B: Answers from documents (RAG)** | |
| 5 | [Choose and read documents](part-b-rag/05-read-documents.md) | |
| 6 | [Clean and chunk](part-b-rag/06-clean-and-chunk.md) | |
| 7 | [Embeddings and vector search](part-b-rag/07-embeddings.md) | |
| 8 | [Cortex Search](part-b-rag/08-cortex-search.md) | |
| 9 | [Build the RAG chain](part-b-rag/09-rag-chain.md) | Python only for the LangChain part |
| 10 | [Improve and measure RAG](part-b-rag/10-improve-and-measure.md) | |
| | **Part C: Agents** | |
| 11 | [Ask data in English](part-c-agents/11-ask-data.md) | |
| 12 | [The agent loop by hand](part-c-agents/12-agent-loop.md) | |
| 13 | [Cortex Agents](part-c-agents/13-cortex-agents.md) | |
| 14 | [The full agent](part-c-agents/14-full-agent.md) | |
| 15 | [**A multi-agent system**](part-c-agents/15-multi-agent.md) | |
| 16 | [**MCP: share your tools**](part-c-agents/16-mcp-share.md) | `ACCOUNTADMIN`, an AI app |
| 17 | [**MCP: use outside tools**](part-c-agents/17-mcp-connect.md) | `ACCOUNTADMIN`, GitHub |
| | **Part D: Production** | |
| 18 | [Version and release](part-d-production/18-version-and-release.md) | |
| 19 | [Give it to users](part-d-production/19-give-it-to-users.md) | `ACCOUNTADMIN` once |
| 20 | [Safe sources and risks](part-d-production/20-risks.md) | |
| 21 | [Masking and guardrails](part-d-production/21-masking-and-guardrails.md) | **Enterprise** for most steps |
| 22 | [Evaluate the agent](part-d-production/22-evaluate.md) | |
| 23 | [Optimise prompts and models](part-d-production/23-optimise.md) | One step costs more |
| 24 | [Monitor and control cost](part-d-production/24-monitor.md) | `ACCOUNTADMIN` for cost |
| 25 | [Final project and quiz](part-d-production/25-final-project.md) | |

**Short of time?** Lessons 1, 5, 6, 8, 9, 12, 13, 15 and 16 give you the main line.

## Before you start

1. **A Snowflake account.** A free trial works, but AI features stay off until you add a credit card.
2. **A practice account is best.** A few steps change settings of the whole account. They are marked with
   `WARNING` and most are commented out.
3. **Cost.** The data is small on purpose. Two things cost money while you do nothing: the search service
   (switch it off with `SUSPEND`, see Lesson 8) and a running warehouse (it stops by itself after 60
   seconds).
4. **Python** is needed only for the optional programs: `pip install -r python/requirements.txt`
5. **Roles.** `ACCOUNTADMIN` creates the roles, warehouse, monitor and database once (Lesson 1), and later lessons
   use it only for account-level steps. Everything inside `BREWNEST_DB` is created and owned by `BREWNEST_ADMIN`.
   Every name is fully qualified (`BREWNEST_DB.<SCHEMA>.<OBJECT>`), so each statement runs on its own.

## Files

| Folder | Content |
|---|---|
| `part-a-foundations` to `part-d-production` | One guide and one SQL file per lesson |
| [sample_data/docs](sample_data/docs/) | The returns policy (PDF), warranty card (scan) and three help pages |
| `sample_data/unsafe_docs` | Two bad documents, **only** for Lesson 20 |
| [python](python/) | Small programs for Lessons 5, 9, 16 and 19, and a safe login for them |
| [app](app/streamlit_app.py) | The chat app for Lesson 19 |
| [deploy](deploy/) | Agent definition and release program for Lesson 18 |
| [evals](evals/) | Evaluation settings for Lesson 22 |
| [99_cleanup.sql](99_cleanup.sql) | Removes everything |

BrewNest, its documents, products and all people in the data are invented.

## Topic checklist

| Topic | Lesson |
|---|---|
| Traditional software and generative AI, transformers, tokens, context window | 2 |
| Model types, model cards, choosing a model, Cortex Playground | 2 |
| Knowledge cutoff, recent events, private data, hallucination, prompting / RAG / fine-tuning | 2 |
| Message roles, prompt parts, few-shot, chain-of-thought, temperature, top-p, JSON output | 3 |
| Real-time and batch, AI functions, scheduled pipeline | 4 |
| RAG architecture, choosing sources, reading PDF, web pages and scans | 5 |
| Cleaning, chunk size, overlap, semantic, windowed and parent-document chunks | 6 |
| Embedding models, cosine / L2 / L1, KNN and ANN, HNSW | 7 |
| Keyword, vector and hybrid search, filters, refresh, managed and self-managed embeddings | 8 |
| Retriever, prompt, model, parser, LangChain | 9 |
| Context poisoning, lost in the middle, reranking and cross-encoders, hit rate, precision, recall | 10 |
| Faithfulness, answer and context relevancy, answer correctness, ground truth | 10, 22 |
| Text-to-SQL, semantic layer | 11 |
| ReAct, tool descriptions, SQL and Python tools, tool dependencies | 12 |
| Managed and custom agents, LangGraph overview, Agent Bricks mapping | 13 |
| Short-term and long-term memory, traces, spans | 14 |
| **Multi-agent systems, supervisor pattern, shared tools** | 15 |
| **MCP: managed, external and custom servers, OAuth, tokens** | 16, 17 |
| Packaging, versions, rollback, dev / test / prod, automated release, prompt versions | 18 |
| CI/CD: what can change, what to test, updating the knowledge base, DCM Projects | 18 |
| Chat app, REST API, pay-per-token and provisioned throughput, Teams and Slack overview | 19 |
| Authentication: PAT, OAuth M2M, on behalf of the user, secrets on the server | 16, 19 |
| Governance, licences, prompt injection, jailbreak, prompt extraction, data exfiltration | 20 |
| Masking, row rules, guardrails, block or mask, too many refusals, log mode | 21 |
| Code and model scoring, BLEU, ROUGE, perplexity, loss, toxicity, benchmarks, human review | 22 |
| DSPy idea, prompt optimisation, quality / speed / cost | 23 |
| Usage, latency, errors, live sampling, budgets, alerts | 24 |

### Topics without an exact match in Snowflake

If you come from a Databricks course, these names have no direct partner. The lesson explains the idea and
what to use here.

| Name | In this course | Lesson |
|---|---|---|
| Top-k setting | Explained. Snowflake has temperature and top-p | 3 |
| Vector Search endpoint types, LSH and FAISS index choice | Explained. Cortex Search chooses for you | 7, 8 |
| Prompt registry | Agent versions, Git and a small table | 18 |
| MLflow packaging, Unity Catalog or Workspace registry | Agents are objects with versions | 18 |
| Ready-made semantic chunking | Explained. Chunk by heading instead | 6 |
| Memory across conversations | You build it: one table, two tools | 14 |
| Ready-made groundedness score for agents | You build it: a custom metric | 22 |
| Llama Guard | Explained, with Snowflake's guardrail setting | 21 |
| Databricks AI Security Framework | The idea only | 20 |
| AI Playground | Cortex Playground in Snowsight | 2 |
| Unity Catalog volume | A stage (`@DOC_STAGE`) | 5 |
| PySpark over many files | SQL over `DIRECTORY(@stage)`, run by the warehouse | 5 |
| Change Data Feed for Delta Sync | `CHANGE_TRACKING = TRUE` on the chunk table | 6, 8 |
| Agent Bricks (Knowledge Assistant, Supervisor, Information Extraction) | Built from the parts of Lessons 6, 13 and 15 | 13 |
| ResponsesAgent | A Cortex Agent: messages in, content out | 13 |
| Model Serving endpoint, Review App | The agent object, its REST API, and Snowsight's agent chat | 13, 19 |
| Declarative Automation Bundles | Scripts with the Snowflake CLI, or DCM Projects | 18 |
| AI Gateway, inference logging | Agent observability events and `ACCOUNT_USAGE` views | 24 |

## Known limitations

- Dates count back from the day you load the data. If answers about return windows look wrong, run Lesson
  1, STEP 4 again.
- The return rules are in the PDF **and** in the function `CHECK_RETURN_WINDOW`. Change both.
- `BREWNEST_ROUTER` finds the customer from the Snowflake login. A public website needs its own login and
  must pass the customer safely (Lesson 19).
- Agent version aliases are stored in capitals. Call `BREWNEST_ASSISTANT!PRODUCTION`; `!production` fails
  with "Version not found".
- New accounts cannot use the old `SNOWFLAKE.CORTEX.COMPLETE` function. The course uses `AI_COMPLETE`.
- Model names go out of date. The course uses `claude-haiku-4-5`, `claude-sonnet-4-6` and `llama3.3-70b`.
  To change one, search for its name in this folder.

## Cleanup

Run [99_cleanup.sql](99_cleanup.sql). It shows you what is there before it deletes anything.
