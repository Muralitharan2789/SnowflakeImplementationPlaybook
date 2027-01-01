# Snowflake Implementation Playbook

Hands-on Snowflake learning material. You build real things in your own account, break them, fix them, and prove that
they work.

## Choose where to start

| You want to | Start here | You need |
|---|---|---|
| Learn how Snowflake works: warehouses, storage, loading, security, performance | [00 · FinCore platform course](00-fincore-platform-course/README.md) | Basic SQL |
| Check data automatically and find the bad rows | [01 · Metadata-driven data quality](01-metadata-driven-data-quality/README.md) | SQL, and a first look at stored procedures |
| Build an AI assistant: RAG, agents, multi-agent, MCP | [02 · AI support assistant with Cortex](02-cortex-ai-support-assistant/README.md) | Basic SQL. No AI knowledge |

**New to Snowflake?** Do them in order: 00 Foundations, then 01, then 02. Each one is complete on its own, with its own
database and its own cleanup, so you can also take only the one you need.

## What is inside

| | 00 · FinCore platform | 01 · Data quality | 02 · AI assistant |
|---|---|---|---|
| **Format** | 8 foundation lessons, 6 performance lessons, 1 theory chapter | 1 guided project in 13 acts, plus an extension | 25 short lessons |
| **Story** | A bank, FinCore | A sales warehouse (TPC-H) | A coffee machine shop, BrewNest |
| **Time** | About 20 h + 21.5 h | Self-paced | Self-paced |
| **Creates** | `FINCORE_*`, `FC_*`, `FR_*`, `AR_*` | `DMF_DEMO_DB` | `BREWNEST_*` |
| **Edition** | Enterprise | Enterprise | Any for most lessons |

## Before you run anything

1. **Use a practice account.** Some lessons create roles, users and account-level objects.
2. **Read the script first**, then run it one section at a time. Compare what you see with the expected result.
3. **Clean up when you stop.** Every project has a `99_cleanup` script. Schedules, search services and some serverless
   features cost money while you do nothing.
4. **Never save secrets in this repository.** Private keys (`*.p8`, `*.pem`) are ignored by git as a safety net.

Structure, conventions and planned lessons: [PLAYBOOK_PLAN.md](PLAYBOOK_PLAN.md).
