# 00 · Snowflake platform course

You are the Snowflake engineer for **FinCore Bank**, an invented client. You build its platform, measure how Snowflake
behaves, and repair what breaks. Each lesson starts with a ticket, like real work.

## Learning path

**New here?** Read [HOW_TO_USE.md](HOW_TO_USE.md) first (5 minutes): what each file in a lesson folder is for, the
two routes through a lesson, and how to run the Python scripts.

| Stage | What you do | Time | Start |
|---|---|---|---|
| **1 · Foundations** | Platform setup, warehouse sizing, pruning, recovery, caching, file loading, JSON, access control | About 20 h | [Foundations](1-foundations/README.md) |
| **2 · Practitioner** | Performance week: diagnose, rewrite, cluster, search, accelerate, then a timed clinic | About 21.5 h | [P05 Performance week](2-practitioner/P05-performance-week/README.md) |
| **3 · Architect** | How to design a target platform and defend the decisions | About 40 min reading | [A01 Theory](3-architect/A01-target-state-platform/THEORY.md) |

**Know some of this already?** The [Day 1 diagnostic](1-foundations/00-diagnostic/00_PLAN.md) shows which Foundations
lessons you can skip.

**The stages build on each other.** Practitioner uses the FinCore databases and roles from Foundations, so keep them.
A01 is reading only, but it refers to F01, F03, F05 and F08.

## Also useful here

- **Data checks:** F06 and F07 show bad rows and changing JSON.
  [Metadata-driven data quality](../01-metadata-driven-data-quality/README.md) shows how to check for them automatically.
- **AI:** once the data is trusted, [the Cortex course](../02-cortex-ai-support-assistant/README.md) builds on the same
  ideas of roles, cost and monitoring.

Some lessons mention codes such as P01, P02 or A02. Those lessons are planned and not written yet; see the
[roadmap](../PLAYBOOK_PLAN.md#roadmap). You do not need them for anything here.

## Roles and names

| Stage | Run as | Owns |
|---|---|---|
| Foundations F01–F07 | `SYSADMIN` | Warehouses `FC_*`, databases `FINCORE_*` and everything in them |
| F08 onwards | `SYSADMIN` keeps databases and schemas | Objects inside move to `FR_DATA_ENGINEER` |
| Practitioner (P05) | `FR_DATA_ENGINEER` | Everything in `FINCORE_RAW.PERF_LAB` and `FINCORE_ADMIN.OPS` |

`ACCOUNTADMIN` is used only for resource monitors, `ACCOUNT_USAGE` and `SNOWFLAKE` database roles. If you ever
created a `FINCORE_*` database as `ACCOUNTADMIN`, F01 section 2 shows how to hand it back to `SYSADMIN`.
All object names are fully qualified, so each statement runs on its own.

## Cleanup

| You are | Run |
|---|---|
| Finished with Performance week | [99_cleanup_week.sql](2-practitioner/P05-performance-week/99_cleanup_week.sql) |
| Finished with the whole course | [99_cleanup_foundations.sql](1-foundations/99_cleanup_foundations.sql), which removes everything |
