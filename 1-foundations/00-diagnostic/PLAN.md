# Day 1 Diagnostic (Foundations)

**Time:** about 3 hours | **Goal:** find out which Foundations lessons you can skip, and build the platform on the way.

## Rules
- No docs, no AI, no solutions folder. Snowsight autocomplete is fine.
- Keep to the time limit. Running out of time counts as "not passed". That's not a failure: it's your route.
- Each test builds on the one before. After every lesson's test, **pass or fail, run that lesson's fast-forward
  script** (listed below) so the next test has what it needs.

## Before you start (10 min)
- [ ] You can switch to `ACCOUNTADMIN`, `SYSADMIN`, `SECURITYADMIN`, `USERADMIN` in Snowsight.
- [ ] Python 3.9+ with `pip install "snowflake-connector-python>=3.6" snowflake-cli` (needed only if you go on to do F02 for real).
- [ ] Git Bash has `openssl` (`openssl version`).

## Run order

| # | Skip Test (in each lesson's PLAN.md) | Limit | Then run (pass or fail) | Passed? |
|---|---|---|---|---|
| F01 | Platform DDL, credits query, dropped tables, warehouse standards query | 25 min | `F01/00_fast_forward.sql`, then `F01/01b_seed_source.sql` (3-8 min) | ☐ |
| F02 | Spilling, concurrency, query-history query, auto-suspend maths | 20 min | `F02/00_fast_forward.sql` | ☐ |
| F03 | Pruning stats SQL, clustering info, filter predictions, sort strategy | 20 min | `F03/00_fast_forward.sql` (8-12 min) | ☐ |
| F04 | Restore a bad update, the UNDROP trap, clone at a time, transient vs permanent | 20 min | `F04/00_fast_forward.sql` | ☐ |
| F05 | The 3 caches, result reuse rules, morning slowness | 15 min | (nothing to run) | ☐ |
| F06 | Validate, load with rejects, Parquet with no DDL, JSON with lineage | 30 min | `F06/00_source_drop.sql`, then `F06/00_fast_forward.sql` | ☐ |
| F07 | JSON path discovery, nested + array query, zero-rule events, TRY_ casts | 20 min | `F07/00_source_drop.sql`, the setup block of `F07/02_break_fix.sql`, then `F07/00_fast_forward.sql` | ☐ |
| F08 | Role design, future grants, precedence, admin roles, managed access | 30 min | `F08/00_fast_forward.sql`, then create the service user (F08 PLAN step 6) | ☐ |

**After the diagnostic, the F08 role model is in place.** Lessons you then do for real still run as SYSADMIN,
so tables they create are owned by SYSADMIN. When you finish the week, re-run `F08/00_fast_forward.sql` once to
hand everything back to `FR_DATA_ENGINEER`.

For F01 and F06 the Skip Test asks you to build things for real. Run your own SQL first, then the fast-forward on
top: the scripts are written to be re-runnable.

## Marking
Check your answers against each lesson's `solutions/solutions.sql`. A test counts as passed only if **every**
question is right. "Mostly" means do the lesson: it'll take you less time than the listed hours.

## Your route for the week
| Lesson | Passed → do only the asset (30 min) | Not passed → full lesson | Hours |
|---|---|---|---|
| F01 | ☐ | ☐ (2 h) | |
| F02 | ☐ | ☐ (3 h) | |
| F03 | ☐ | ☐ (2.5 h) | |
| F04 | ☐ | ☐ (2 h) | |
| F05 | ☐ | ☐ (1.5 h) | |
| F06 | ☐ | ☐ (3 h) | |
| F07 | ☐ | ☐ (2 h) | |
| F08 | ☐ | ☐ (4 h) | |
| **Total** | | | |

Time left over this week: start the capstone reading list, or do the stretch goals of the lessons you skipped.

## Team use
If several people take the diagnostic, share the route table in your weekly session. Pair someone who passed a
lesson with someone who didn't: teaching it back is the fastest way to lock it in (that's L4 in week 9).

## Note on the Practitioner stage
The Practitioner diagnostic ships with the Practitioner lessons. Take it at the start of week 2.
