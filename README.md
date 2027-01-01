# Snowflake Implementation Playbook

Hands-on Snowflake learning material. You build real things in your own account, break them, fix them, and prove that
they work.

## Choose where to start

| You want to | Start here | You need |
|---|---|---|
| Learn how Snowflake works: warehouses, storage, loading, security, performance | [00 · Snowflake platform course](00-snowflake-platform-course/README.md) | Basic SQL |
| Check data automatically and find the bad rows | [01 · Metadata-driven data quality](01-metadata-driven-data-quality/README.md) | SQL, and a first look at stored procedures |
| Build an AI assistant: RAG, agents, multi-agent, MCP | [02 · AI support assistant with Cortex](02-cortex-ai-support-assistant/README.md) | Basic SQL. No AI knowledge |

These are **three separate courses**. Pick one, finish it, then move to the next. Each has its own database and its own
cleanup, so you can also take only the one you need.

## Study order

New to Snowflake? Work down this list and tick off each step.

**Course 00 · Snowflake platform**

1. [ ] [Foundations F01 to F08](00-snowflake-platform-course/1-foundations/README.md), in number order
2. [ ] [Performance week P05a to P05f](00-snowflake-platform-course/2-practitioner/P05-performance-week/README.md), setup first
3. [ ] [A01 theory](00-snowflake-platform-course/3-architect/A01-target-state-platform/THEORY.md), reading only
4. [ ] [Cleanup](00-snowflake-platform-course/README.md#cleanup)

**Course 01 · Data quality**

5. [ ] [The guided project](01-metadata-driven-data-quality/README.md), ACT 0 to ACT 12
6. [ ] Optional: [the Claude MCP extension](01-metadata-driven-data-quality/extension-claude-mcp/README.md), before you clean up

**Course 02 · AI assistant**

7. [ ] [Lessons 01 to 25](02-cortex-ai-support-assistant/README.md), in number order. Read the `.md`, then run the `.sql` with the same number

**Inside a lesson folder**, work through the numbered files from lowest to highest. Two kinds of file are exceptions:
`90_fast_forward.sql` is only for people who skip the lesson, and `99_cleanup` is only for when you have finished.

## What is inside

| | 00 · Snowflake platform | 01 · Data quality | 02 · AI assistant |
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
5. **Check which role you are using.** Every script names its role at the top (`USE ROLE ...`). Objects belong to
   the role that created them, so a database created as `ACCOUNTADMIN` cannot be used by `SYSADMIN` later
   ("Insufficient privileges"). `ACCOUNTADMIN` appears only for account-level steps, and the script switches back.
6. **Every name is fully qualified** (`DATABASE.SCHEMA.OBJECT`, stages as `@DATABASE.SCHEMA.STAGE`). You can run any
   single statement without first running `USE DATABASE` or `USE SCHEMA`.

Structure, conventions and planned lessons: [PLAYBOOK_PLAN.md](PLAYBOOK_PLAN.md).
