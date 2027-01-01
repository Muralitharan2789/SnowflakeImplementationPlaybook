# P05a: Diagnose — find the worst queries and read the Query Profile

**Time:** 3 hrs | **Cost:** about 0.5-1 credit | **Depends on:** week setup (`../00-week-setup/00_week_setup.sql`)

## Ticket
> The CFO: "The month-end dashboard takes 4 minutes. The vendor says buy a bigger warehouse. Before anyone
> spends money, tell me **why** it's slow, with evidence. And give me a list of our 10 worst queries every week."

### Acceptance criteria
1. A **top-N report** exists in two forms:
   - an immediate one for one warehouse, from `INFORMATION_SCHEMA`;
   - the view `FINCORE_ADMIN.OPS.V_TOP_QUERY_PATTERNS_7D`, account-wide from `ACCOUNT_USAGE`, grouped by
     query pattern and ranked by cost.
2. `FINCORE_ADMIN.OPS.DIAGNOSE('<query_id>')` returns the key numbers and a one-line verdict for any of your queries.
3. You diagnosed the 5 workload queries (W1-W5) and wrote the bottleneck of each in the lesson worksheet.
4. Break/fix: you **proved** the CFO dashboard was waiting in a queue, not slow, and fixed it without a bigger size.
5. `03_prove.sql` returns all `PASS`.

## Skip Test (25 minutes, no docs, no AI)
1. Write a query that returns your 10 longest queries of the last 24 hours on one warehouse, with % partitions
   scanned, GB spilled to remote storage and seconds queued. (Know which history source has which columns.)
2. The same dashboard query runs 2,000 times a day with different dates in the WHERE clause. Which column lets you
   group those runs as one pattern?
3. A Query Profile shows: TableScan 2% of the time, 4,100 of 4,200 partitions; Join 85% of the time, output rows 900M
   from 3M input rows; no spill. What is the problem, and what's the first fix?
4. `EXPLAIN` says `partitionsAssigned = partitionsTotal`, but the Query Profile shows only 2% of partitions scanned.
   Who is right, and why do they differ?
5. Elapsed 4 min 10 s, of which 3 min 40 s was queued. Write the change you'd make, and say why a bigger size is the wrong fix.

Pass = all 5 correct (answers in `solutions/`). Then run `90_fast_forward.sql` and fill in the lesson worksheet.

## Steps
1. [ ] `01_lab.sql` section 1: run the 5-query "workload" (about 6-8 min on XS).
2. [ ] Section 2: the top-N report, immediate version (`YOUR TURN 1`) and account-wide version (`YOUR TURN 2`).
3. [ ] Section 3: open W3 in the Query Profile, then read the same profile as rows with `GET_QUERY_OPERATOR_STATS`.
4. [ ] Section 4: `EXPLAIN` vs what really happened.
5. [ ] Section 5: build `DIAGNOSE` (`YOUR TURN 3`: write the verdict rules) and run it on W1-W5.
6. [ ] `02_break_fix.sql`: the CFO dashboard (uses the F02 concurrency script).
7. [ ] `03_prove.sql`. All `PASS`.
8. [ ] Fill in `worksheet/diagnosis_sheet.md`.

## Things to watch
- **Look before you fix.** Most "slow" queries fall into one of six groups:
  1. waiting in a queue
  2. compiling for too long
  3. no pruning
  4. a join that multiplies rows
  5. spilling to disk
  6. simply a big job

  Each has a different fix. A bigger warehouse fixes only 5 and 6.
- **Which history source to use:**

  | Source | Delay | Covers |
  |---|---|---|
  | `INFORMATION_SCHEMA` | Immediate | Last 7 days, your queries and warehouses you MONITOR |
  | `ACCOUNT_USAGE.QUERY_HISTORY` | Up to 45 minutes | 365 days, whole account |
  | `QUERY_ATTRIBUTION_HISTORY` (credits per query) | Up to 8 hours | Whole account |

  For a weekly report, the delay doesn't matter. When you're investigating right now, use `INFORMATION_SCHEMA`.
- **`EXPLAIN` only knows compile-time pruning.** Pruning that happens at run time, through join filters, is
  visible only in the profile after the query has run.
- **Queue time and execution time are separate columns.** A query that waits 3 minutes and runs for 30 seconds
  has a capacity problem, not a SQL problem.

## Stretch goals
- Schedule `V_TOP_QUERY_PATTERNS_7D` as a weekly email: an Alert or Task with `SYSTEM$SEND_EMAIL`, which comes back in A06.
- Add a "regressed" flag: patterns whose average elapsed time this week is more than twice last week's.

## Notes
(write what you learn here)
