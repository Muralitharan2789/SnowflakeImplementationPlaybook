# How to use a lesson

Every lesson folder has the same files. You never need all of them. This page says what each one is for and in
what order to run them.

## What each file is for

| File | What it is | When you use it |
|---|---|---|
| `00_PLAN.md` | The ticket, acceptance criteria, Skip Test and step list | **Always first.** Read it before anything else |
| `00_source_drop.sql` (F06, F07) / `01b_seed_source.sql` (F01) | Puts source data in place | Once, when the plan tells you to |
| `01_lab.sql` **or** `01_lab.ipynb` | The build. Gaps marked `YOUR TURN n` are for you to fill | Normal route. Use the `.sql` **or** the notebook, not both |
| `02_break_fix.sql` | A challenge: something gets broken, you find and fix it | After the lab |
| `03_prove.sql` | Automatic checks. Every row must say `PASS` | After the break/fix |
| `worksheet/*.md` | Your write-up: numbers, decisions, runbook | Last. This is what you reuse with clients |
| `solutions/solutions.sql` | Answers to the YOUR TURNs, the break/fix and the Skip Test | Only when stuck for 15+ minutes, or to check your work |
| `90_fast_forward.sql` | Builds the lesson's end state without doing the lab | **Only** if you passed the Skip Test |
| `99_cleanup.sql` | Removes the lesson's temporary objects | After prove and the worksheet are done |
| `*.py` (F02, P05e) | Load-test scripts you run from a terminal | When the lab says so (see "Python scripts" below) |

## Route A: do the lesson (the normal route)

1. **Read** `00_PLAN.md`: the ticket and acceptance criteria.
2. **Build**: run `01_lab.sql` (or `01_lab.ipynb`) section by section. Fill every `YOUR TURN`.
   Read each section's NOTE before running it.
3. **Break and fix**: run the setup block of `02_break_fix.sql` without reading it closely, then solve the challenge
   in the same file (your queries go under "your query / fix here").
4. **Prove**: run `03_prove.sql`. Fix anything that says `FAIL`, then run it again.
5. **Write up**: fill in `worksheet/*.md` with the numbers you measured.
6. **Clean up**: run `99_cleanup.sql` if the lesson has one.

## Route B: skip the lesson (you already know it)

1. Take the **Skip Test** in `00_PLAN.md`: timed, no docs, no AI. Check your answers in `solutions/`.
2. All correct: run `90_fast_forward.sql`, fill in the worksheet, and go to the next lesson.
   Not all correct: use Route A.
3. You don't need `02_break_fix.sql` on this route. `03_prove.sql` is optional: in lessons that measure things
   (F02, P05a, P05d) it shows `FAIL` for the measurements you skipped. That's expected. Each `00_PLAN.md` says
   what its fast-forward covers.

Lessons without a `90_fast_forward.sql` (F05, P05b, P05c, P05e) have nothing later lessons depend on: if you pass
the Skip Test, just fill in the worksheet.

## Rules that save you time

- **Same session.** Some steps use session variables (`SET BAD_QID = ...`) or this session's history
  (`QUERY_HISTORY_BY_SESSION`). Run the lab, break/fix and prove in the **same worksheet or notebook**, without
  reconnecting. If you lose the session, re-run the step that sets the variable.
- **Roles.** Each file switches roles itself (`USE ROLE ...`). Don't change role in between unless a comment tells
  you to. Foundations runs as `SYSADMIN`; F08 builds the functional roles; Practitioner runs as `FR_DATA_ENGINEER`.
- **Some statements are meant to fail** (they say so in a comment, e.g. F04's `UNDROP`, P05e's join MV). Run them on
  their own, read the error, and carry on.
- **Stuck more than 15 minutes on a YOUR TURN?** Read `solutions/`, then write what you missed in the Notes section of
  `00_PLAN.md`.
- **Don't run cleanup early.** Later lessons build on earlier ones. Only `99_cleanup_foundations.sql` removes
  everything, and only when you're stopping the course.
- **History functions.** `INFORMATION_SCHEMA.QUERY_HISTORY*` is real-time but covers at most 7 days and has no spill
  or partition columns. `SNOWFLAKE.ACCOUNT_USAGE.QUERY_HISTORY` has everything but lags by up to 45 minutes.

## Notebooks (`01_lab.ipynb`)

The notebook is the same lab as `01_lab.sql`, split into cells: markdown for the notes, SQL cells for the steps.
Run the cells top to bottom in one notebook session. A SQL cell only shows the result of its **last** statement, so
queries you need to look at sit at the end of their cell. Fill YOUR TURN cells in place. The other files
(`02_break_fix.sql`, `03_prove.sql`, ...) are still `.sql`; run them in a worksheet afterwards.

## Python scripts (F02 `concurrency_test.py`, P05e `lookup_load_test.py`)

These run on your own computer, not in Snowsight.

1. Install the connector once: `python -m pip install "snowflake-connector-python>=3.6"`
2. Add a connection named `fincore` to `~/.snowflake/connections.toml`
   (Windows: `%USERPROFILE%\.snowflake\connections.toml`):
   ```toml
   [fincore]
   account = "<orgname-accountname>"          # e.g. from SELECT CURRENT_ORGANIZATION_NAME(), CURRENT_ACCOUNT_NAME()
   user = "<your user>"
   password = "<password or programmatic access token>"
   # authenticator = "username_password_mfa"  # if your user has MFA
   role = "SYSADMIN"
   ```
   Use `authenticator = "externalbrowser"` only if your account has SSO; otherwise the login fails with error 390190.
   Keep this file out of git.
3. Open a terminal in the folder that **contains** `00-snowflake-platform-course` and run the command from the lab, e.g.
   `python 00-snowflake-platform-course/1-foundations/F02-warehouse-sizing/concurrency_test.py --connection fincore --n 16 --tag F02_CONC_1C`
