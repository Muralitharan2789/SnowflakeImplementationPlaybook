# SnowflakeImplementationPlaybook
Hands-on, runnable Snowflake implementations of real-world patterns: data quality, governance, Cortex AI, and more. Each folder is one self-contained lesson with setup, a full walkthrough, and cleanup scripts.

## Lessons

| # | Lesson | Topics |
|---|---|---|
| 01 | [Metadata-Driven Data Quality](01-metadata-driven-data-quality/) | Data Metric Functions (DMFs), metadata control table, JavaScript procedures, audit log and alerts |
| 02 | [AI Support Assistant with Cortex](02-cortex-ai-support-assistant/) | 25 beginner lessons: AI functions, RAG, Cortex Search, agents, multi-agent routing, MCP, evaluation, guardrails, cost control |

## How to use

Each lesson folder has its own `README.md`. Run the numbered SQL files from top to bottom, then the
`99_cleanup.sql` script to remove everything the lesson created.
