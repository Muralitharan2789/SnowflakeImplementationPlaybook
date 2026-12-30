# Lesson 11: Ask data in English

**You will build:** a "semantic view", so people can ask questions about sales without writing SQL.
**File:** [11-ask-data.sql](11-ask-data.sql) · **Time:** about 35 minutes · **Edition:** any

## Why

The shop manager asks: "Which product brings the most money?" RAG cannot answer this. No document
contains the answer, and a model must not guess a sum. The question needs **SQL**, written from English.

## See it

### Three ways to get information

| Way | Question | How it works |
|---|---|---|
| **Function** | "Where is order O-5001?" | Fixed SQL. Always the same steps. Safest |
| **Retriever** | "Can I return an opened machine?" | Search in documents (Part B) |
| **Text-to-SQL** | "Revenue by state?" | The model writes new SQL for each question |

Use a function when the question is always the same. Use text-to-SQL when you cannot know the questions
in advance.

### Why the model needs help

Is "revenue" with or without returned orders? Does "sales" mean money or pieces? Two people at BrewNest
would answer differently, and so would a model. A **semantic view** writes the answers down once.

```
 question --> Cortex Analyst --> reads SHOP_ANALYTICS --> writes SQL --> your warehouse runs it
                                 names, joins, metrics
```

> **If you know Databricks:** this lesson does the job of *Genie*. The semantic view plays the part of the
> Genie space's instructions and example queries.

## Build it

Run [11-ask-data.sql](11-ask-data.sql): prepare the order value, create the semantic view, use it from
SQL, then ask questions in Snowsight under **AI & ML → Cortex Analyst**.

## Check it

- 14 orders, 2 returned, return rate about 0.143.
- The product with the most revenue is the **Barista Pro** ($1,198.00). Analyst and your own SQL agree.

## Common mistakes

| Mistake | Fix |
|---|---|
| Metrics without a description | Write what is included and what is not ("without returned orders") |
| Adding every table you own | Start with 3 to 5 tables for one topic |
| Believing the number without looking | Open the SQL. Save good ones as verified queries |
| Giving this tool to customers | It can read **all** orders. It is for staff only (see Lessons 14 and 21) |

## Quiz

1. Which of the three ways fits "What does error E-31 mean?"
2. What does a verified query do?

<details><summary>Answers</summary>

1. The retriever. The answer is in a document.
2. It gives Analyst a checked SQL answer for a known question, and an example for similar ones.
</details>

**Next:** [Lesson 12: The agent loop by hand](12-agent-loop.md)
