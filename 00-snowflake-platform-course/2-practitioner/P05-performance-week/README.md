# P05 Performance Week: Query Optimization and Search Optimization

**About 21.5 hours | about 6-12 credits | runs as `FR_DATA_ENGINEER` on `FC_PERF_WH` (XS)**

Tuning is the skill clients notice first. In Foundations you met the pieces: sizing and spill (F02),
pruning (F03), caches (F05). This week turns them into one method you can repeat on any account:

> **Measure -> diagnose from the Query Profile -> choose the right fix -> prove it, with cost.**

## Two rules for the whole week

**1. Every fix is proved, not claimed.** You record a "before" and an "after" with `MEASURE_QUERY`, then
`PERF_COMPARE` checks that:
- the result is the same (`HASH_AGG(*)` before = after),
- the work is at least 50% lower (MB scanned or elapsed time),
- and nothing spills to remote storage.

You also write down the cost: warehouse credits plus serverless credits for clustering, Search Optimization,
Query Acceleration, materialized views and dynamic tables.

**2. Keep the existing approach, add the alternate best approach.** Nothing you already know is thrown
away. Each lesson builds the usual approach first, then the newer option beside it on the same data, and
measures both. You finish with the rule for when each one wins. Every pair goes into the running
**Replacement decision matrix** ([P05e worksheet](P05e-accelerate-precompute-serve/worksheet/replacement_decision_matrix.md)).

| Problem | Existing approach (keep) | Alternate best approach (add) | Lesson |
|---|---|---|---|
| Slow query | Bigger warehouse | Rewrite the SQL first | P05b |
| Queries waiting at peak | Bigger warehouse (scale up) | More clusters (scale out) | P05a |
| Badly clustered table | Sorted rewrite on load (F03) | Clustering key + automatic clustering | P05c |
| Point lookups on a non-clustered column | Second copy sorted by that column | Search Optimization Service | P05d |
| Unpredictable big scans | Bigger warehouse for that query | Query Acceleration Service | P05e |
| Repeated aggregation that now needs a join | Materialized view | Dynamic table | P05e |
| Hundreds of concurrent sub-second app lookups | Multi-cluster standard warehouse | Interactive table + interactive warehouse | P05e |
| App also writes single rows with locks | (none in analytics) | Hybrid tables (design only) | P05e |

## Order

| Day | Lesson | Hours | Folder |
|---|---|---|---|
| 1 | Setup + **P05a** Diagnose: find the worst queries and read the Query Profile | 0.5 + 3 | [P05a-diagnose](P05a-diagnose/00_PLAN.md) |
| 2 | **P05b** SQL rewrites: 6 slow reports, same XS warehouse | 4 | [P05b-sql-rewrites](P05b-sql-rewrites/00_PLAN.md) |
| 3 | **P05c** Clustering keys: start automatic clustering early, check back later | 4 | [P05c-clustering](P05c-clustering/00_PLAN.md) |
| 4 | **P05d** Search Optimization: fraud lookups across 33M rows | 4 | [P05d-search-optimization](P05d-search-optimization/00_PLAN.md) |
| 5 | **P05e** Accelerate, precompute and serve: QAS, MV vs DT, interactive tables | 4.5 | [P05e-accelerate-precompute-serve](P05e-accelerate-precompute-serve/00_PLAN.md) |
| 5 | **P05f** Performance clinic: 10 sealed queries, 90 minutes | 2 | [P05f-clinic](P05f-clinic/00_PLAN.md) |

## Start here

How the files in each lesson fit together: [HOW_TO_USE.md](../../HOW_TO_USE.md). Each lab is also a notebook
(`01_lab.ipynb`).

1. Finish Foundations, or fast-forward it. This week needs only Foundations, so you can start it straight away.
2. Run [00_week_setup.sql](00-week-setup/00_week_setup.sql) once (10-15 min).
3. **Skip route:** take each lesson's Skip Test (in its 00_PLAN.md) at the start of the day. If you pass, run that
   lesson's `90_fast_forward.sql` if it has one (only P05a and P05d do: they build helpers later lessons need; P05b,
   P05c and P05e have nothing to carry forward), and still fill in its worksheet. After a fast-forward, the lesson's
   `03_prove.sql` shows FAIL for the measurements you skipped; that's expected. **P05f, the clinic, cannot be
   skipped:** it is the test.

## Toolkit (created by the setup)

```sql
-- Run and record a query (no trailing semicolon inside $$ $$)
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05B_Q1_BEFORE', $$SELECT ...$$);
-- Same result? Less work?
CALL FINCORE_ADMIN.OPS.PERF_COMPARE('P05B_Q1_BEFORE', 'P05B_Q1_AFTER');
-- Everything you measured this week
SELECT * FROM FINCORE_ADMIN.OPS.PERF_EVIDENCE ORDER BY RUN_AT DESC;
-- Built in P05a: one-line verdict for any query id
CALL FINCORE_ADMIN.OPS.DIAGNOSE('<query_id>');
```

## Measuring honestly
- The result cache is turned off inside `MEASURE_QUERY`. The **warehouse cache is not**: a second run reads
  from local SSD and looks faster. Compare **MB scanned and partitions** first and elapsed time second.
  If elapsed time is the deciding number, run both versions twice and use the second run of each.
- Use the same warehouse and size for before and after, unless warehouse size is the thing you're testing.
- Elapsed time on an XS warehouse varies between runs. Treat a 10% difference as noise and 50% as real.

## Cost
| Item | Credits (approx.) |
|---|---|
| Setup (one MEDIUM sort, clones are free) | 0.3-0.5 |
| P05a-P05b (scans on XS) | 1.5-2.5 |
| P05c automatic clustering on 33M rows | 1-3 (serverless) |
| P05d Search Optimization build | 1-3 (serverless) + a little storage |
| P05e QAS, MV, DT | 1-2 |
| P05e interactive warehouse (optional) | depends on how long it runs: **suspend it straight after the test** |
| P05f clinic | 0.5-1 |

All FC_ warehouses are covered by `FC_MONTHLY_RM` (50 credits). Serverless features are not: they are
watched through `*_HISTORY` views in each lesson, and the week ends with [99_cleanup_week.sql](99_cleanup_week.sql).

## End of the week, you can
- find the worst queries in any account in 10 minutes,
- read any Query Profile and name the bottleneck,
- rewrite bad SQL and prove the result didn't change,
- choose, estimate the cost of, and defend a clustering key,
- configure Search Optimization only where it pays,
- use QAS, materialized views, dynamic tables and interactive tables deliberately, with numbers for each choice.
