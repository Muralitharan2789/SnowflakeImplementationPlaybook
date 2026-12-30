# Lesson 1: Setup and cost safety

**You will build:** a safe practice area with a spending limit, and the shop data for the whole course.
**File:** [01-setup.sql](01-setup.sql) · **Time:** about 20 minutes · **Edition:** any

## Why

You are the new engineer at **BrewNest**, a small online shop for coffee machines. The support team
answers the same questions every day: "Can I return this?", "What does E-27 mean?", "Where is my
order?" Your manager wants an AI assistant.

An assistant needs three things: **knowledge** (the documents), **data** (the orders) and **rules**
(what it may do). Before any of that, you need a place to work where mistakes are cheap.

## See it

```
   YOU
    |  role: BREWNEST_ADMIN (builds)      role: BREWNEST_SUPPORT (only uses)
    v
 BREWNEST_WH  -- the engine that runs SQL, switches off after 60 seconds
    |
    v
 BREWNEST_DB
    |-- APP      customers, products, orders, tickets
    |-- RAG      documents and search          (Part B)
    |-- AGENTS   agents and tools              (Part C)
```

New to Snowflake? Four words are enough to start:

| Word | Meaning |
|---|---|
| **Warehouse** | The computer that runs your query. You pay while it is on |
| **Role** | A set of permissions. You switch roles, like changing a badge |
| **Schema** | A folder for tables and other objects, inside a database |
| **Credit** | The unit Snowflake charges in |

### Two kinds of cost

1. **Warehouse credits**: paid for the time the warehouse runs.
2. **AI credits**: paid for the text a model reads and writes. A short question is very cheap. The
   same question on a million rows is not.

The resource monitor in this lesson limits only the first kind. For the second kind, always test on a
few rows first (`LIMIT 5`). Lesson 24 adds a proper AI budget.

## Build it

1. In Snowsight (the Snowflake website), open a new SQL file and paste in [01-setup.sql](01-setup.sql).
2. Run **STEP 1**. It creates the roles, the warehouse, the limit and the database.
3. Run **STEP 2** and look at the value of `CORTEX_ENABLED_CROSS_REGION`. Change it only if you need to.
4. Run **STEP 3** and **STEP 4** to create the schemas and load the data.

> **Trial accounts:** Snowflake AI features stay off until you add a credit card. Adding one does not
> end the free trial.

## Check it

STEP 5 should show 5 customers, 6 products, 14 orders and 12 tickets. The last query should return a
short greeting. That greeting is your first call to a language model.

## Common mistakes

| You see | Why | Fix |
|---|---|---|
| `Unknown model` or "not available in your region" | The model does not run in your region | Read STEP 2, or use another model name |
| `Insufficient privileges` in STEP 1 | You are not using `ACCOUNTADMIN` | Ask your administrator to run STEP 1 for you |
| Orders look old | You loaded the data some weeks ago | Run STEP 4 again |

## Quiz

1. Which kind of cost does the resource monitor **not** limit?
2. Why do we use two roles and not one?

<details><summary>Answers</summary>

1. AI credits. It limits only warehouse credits.
2. The people who use the assistant should not be able to change it. We also need the second role to
   test what a normal user can see.
</details>

**Next:** [Lesson 2: How generative AI works](02-how-llms-work.md)
