# Playbook plan

For anyone who maintains or extends this playbook. Learners can start from the [README](README.md).

## Structure

```
00-snowflake-platform-course/        one course, lessons build on each other
   1-foundations/                    F01-F08, with a Day 1 diagnostic
   2-practitioner/                   P05 Performance week (00-week-setup, then P05a-P05f)
   3-architect/                      A01 theory chapter
01-metadata-driven-data-quality/     one project, stands alone
   extension-claude-mcp/             optional, needs the project above it
02-cortex-ai-support-assistant/      one course, stands alone
```

## Rules

1. **One topic has one home.** Other lessons link to it and do not copy it.
   Data quality: `01`. Agents and MCP basics: `02`. Performance: `P05`.
2. **Top-level folders are independent.** Each has its own database, README and cleanup.
3. **A lesson says what has been tested.** If it was not run in Snowflake, its README says so.
4. **Every lesson has a check** with an expected result, not only code to run.
5. **Lesson codes stay fixed** (F01, P05...). Links and query tags use them, so a new lesson takes a free code.
6. **Fully qualified names everywhere.** Every object, stage (`@DB.SCHEMA.STAGE`), file format string and
   `INFORMATION_SCHEMA` call uses `DB.SCHEMA.OBJECT`, so any statement runs on its own. `USE DATABASE/SCHEMA` lines
   may stay as a convenience but nothing depends on them (exception: Lesson 22 evaluation, which reads the current schema).
7. **Create as the owning role.** Each script starts with `USE ROLE`. `ACCOUNTADMIN` only for account-level work
   (roles, monitors, integrations, account usage, `SNOWFLAKE` roles); switch back before creating anything inside a
   database. Bootstrap scripts that use `IF NOT EXISTS` show how to repair ownership left by an earlier wrong-role run.

### FinCore lesson format

| File | Purpose |
|---|---|
| `00_PLAN.md` | Ticket, acceptance criteria, Skip Test, steps |
| `01_lab.sql` | The guided lab, with `YOUR TURN` gaps |
| `02_break_fix.sql`, `03_prove.sql` | A fault to find, then a PASS / FAIL check |
| `90_fast_forward.sql` | Builds the end result for learners who pass the Skip Test. It repeats parts of the lab on purpose |
| `99_cleanup.sql` | Removes what the lesson created |
| `solutions/`, `worksheet/` | Answers, and a worksheet the learner keeps |

Some lessons leave out a file that they do not need. File numbers follow the order of use, so keep that when adding one.

## Roadmap

Existing lessons mention these codes, but the lessons are **not written yet**. The topics come from those mentions.

| Code | Topic | Mentioned in |
|---|---|---|
| P01 | Continuous loading from cloud storage | F03, F06, P05b |
| P02 | Pipelines: streams, tasks and dynamic tables | F05, F06, F07, F08, P05e |
| P03 | Not defined. One mention, about loading typed data | P05b |
| P06 | Cost management and budgets | F01, P05e |
| P07 | Masking personal data | F01 |
| P09 | Data sharing | F08 |
| P10 | CI/CD for Snowflake | F01, F06, F08 |
| A01 lab | Rebuild FinCore from one blueprint (the theory exists) | A01 |
| A02 | Network policies and sign-in security | F08 |
| A05 | Replication and recovery across accounts | F08 |
| A06 | Operations: scheduled checks and alerts | F01, P05 |
| Capstone | Final project | Foundations diagnostic, P05 |

P08 and A11 are retired. Their content is now `01-metadata-driven-data-quality` and its extension.

**Suggested order:** P01 and P02 first, because six existing lessons point to them. Then P06, because cost questions come
up in every lesson.

## Open items

- Run `01-metadata-driven-data-quality/extension-claude-mcp` in Snowflake, then update its status note.
