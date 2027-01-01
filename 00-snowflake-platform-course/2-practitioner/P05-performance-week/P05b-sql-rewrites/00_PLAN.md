# P05b: SQL Rewrites — six slow reports, same XS warehouse

**Time:** 4 hrs | **Cost:** about 1-2 credits | **Depends on:** week setup, P05a (or its fast-forward)

## Ticket
> Six FinCore reports are slow. The team's answer has always been "move it to a bigger warehouse".
> Make each one at least 2x cheaper **on the same XS warehouse**, prove that every report still returns
> exactly the same rows, and give the team a checklist so these patterns stop reaching production.

### Acceptance criteria
1. For each of Q1-Q6, `PERF_COMPARE` shows `SAME_RESULT = TRUE`. At least 5 of the 6 show `PASS`: 50%+ less
   MB scanned or elapsed time, and no remote spill.
2. You ran Q1 on a MEDIUM warehouse (the existing approach) and compared its cost per run with your XS rewrite
   (the alternate best approach).
3. Break/fix: you caught a "faster" query that returns different rows, and fixed it so it is both fast and correct.
4. `03_prove.sql` returns all `PASS`.
5. `worksheet/sql_antipattern_checklist.md` is filled in with your measured before/after numbers.

## Skip Test (30 minutes, no docs, no AI)
Rewrite each query so it does at least 50% less work and returns the same result. Say why the original is slow.
1. `SELECT CHANNEL, SUM(AMOUNT) FROM TXN WHERE TO_CHAR(TXN_DATE,'YYYYMM') = '202506' GROUP BY 1`
2. A branch report joins transactions to loans on `BRANCH_ID` and uses `COUNT(DISTINCT ...)` on both sides.
3. Four `SELECT ... UNION SELECT ...` blocks that each scan the same year with a different `CHANNEL` filter.
4. `... JOIN TXN t ON TO_VARCHAR(t.TXN_DATE,'YYYY-MM-DD') = f.ALERT_DATE`
5. A `LEFT JOIN` where someone moved a condition on the right-hand table into `WHERE`. What changes in the result?

Pass = all 5 correct (answers in `solutions/`). Then fill in the lesson worksheet using the sample numbers in the solutions.
There is no fast-forward: nothing later depends on this lesson's objects.

## Steps
1. [ ] `01_lab.sql` section 0: the existing approach. Run Q1 on XS and on MEDIUM, and compare cost per run.
2. [ ] Sections 1-6: for each query, measure BEFORE, write AFTER (`YOUR TURN`), then run `PERF_COMPARE`.
3. [ ] `02_break_fix.sql`: the "faster but wrong" query.
4. [ ] `03_prove.sql`. All `PASS`.
5. [ ] Fill in `worksheet/sql_antipattern_checklist.md`.

## Things to watch
- **Same result first, speed second.** A rewrite that changes the answer is a bug, however fast it is.
  `PERF_COMPARE` checks this with `HASH_AGG(*)`, which ignores row order but not data types. If you change
  a type, for example `FLOAT` vs `NUMBER`, cast it back.
- **The optimizer already does a lot for you.** It drops unused columns from `SELECT *` inside subqueries, and it
  pushes filters down. Your rewrites only pay off where it can't help:
  - row multiplication
  - functions on filter columns
  - repeated scans
  - sorts it can't avoid
  - row-by-row code
- **Rewriting `ROW_NUMBER` as `QUALIFY` is the same query** with nicer syntax. Measure it; don't assume.
- **Warehouse cache:** the second run of anything is faster. Judge on MB scanned and partitions first.

## Stretch goals
- Q3: compare three versions: `ROW_NUMBER` subquery, `QUALIFY`, `MAX_BY`. Which wins, and why?
- Q6: make the Python UDF vectorised (`@vectorized` / pandas). How close does it get to plain SQL?

## Notes
(write what you learn here)
