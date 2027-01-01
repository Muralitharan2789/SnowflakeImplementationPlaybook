# P05e: Accelerate, Precompute and Serve

**Time:** 4.5 hrs | **Cost:** about 1-2 credits, plus the interactive warehouse while it runs (optional part) | **Depends on:** week setup, P05d (or its fast-forward)

## Ticket
> Three complaints reach the platform team in the same week:
> 1. "Month-end ad-hoc scans swamp the warehouse." Someone runs a big, selective scan over 100M rows, and the
>    standing answer is to resize the warehouse for it.
> 2. "The dashboard runs the same daily aggregation 500 times a day." A materialized view serves it, but the
>    business now wants the numbers **by region**, which needs a join.
> 3. "The new customer app needs statements in under a second, for hundreds of users at once." Today it would
>    run on the multi-cluster BI warehouse.
>
> For each one, keep the existing approach, add the alternate best approach beside it, measure both, and write
> down when each one wins.

### Acceptance criteria
1. **Big scans.**
   - Existing approach: measured on a bigger warehouse.
   - Alternate best approach: Query Acceleration on the XS warehouse, after checking that the query is eligible.
   - Both results are the same as the XS baseline, and you have the elapsed time and credits for each.
2. **Repeated aggregation.**
   - Existing approach: a materialized view that the optimizer uses automatically, proved from the profile.
   - When the requirement adds a join, the MV can't do it. Alternate best approach: a dynamic table, built with
     its refresh mode and freshness checked.
   - Freshness tested: the MV is always current; the DT is current within its target lag.
3. **App serving (optional if your region doesn't support it).**
   - Existing approach: the multi-cluster standard warehouse.
   - Alternate best approach: an interactive table on an interactive warehouse.
   - Both load-tested with the same lookups, comparing p50/p95 latency and credits.
   - Hybrid tables covered as a design-only decision.
4. Break/fix: an unlimited Query Acceleration scale factor found and capped, with the speed-up still proved.
5. `03_prove.sql` returns all `PASS` (or `SKIPPED` for the optional interactive part).
6. Worksheets filled in: `performance_decision_tree.md`, plus your rows in `replacement_decision_matrix.md`.

## Skip Test (30 minutes, no docs, no AI)
1. How do you find out whether one specific query would benefit from Query Acceleration, and by how much, before turning it on?
2. What does `QUERY_ACCELERATION_MAX_SCALE_FACTOR = 0` mean? What would you set, and how would you choose it?
3. A dashboard queries the base table, but you built a materialized view. How do you prove the MV was used?
4. Give two things a materialized view can't do that a dynamic table can, and one thing an MV does that a DT doesn't.
5. When would you put an app's lookups on interactive tables instead of a multi-cluster warehouse, and when on hybrid tables?

Pass = all 5 correct (answers in `solutions/`). No fast-forward is needed: nothing later depends on these objects.
Fill in the worksheets from the solutions' sample numbers.

## Steps
1. [ ] `01_lab.sql` Part A: the big scan. Baseline, existing (MEDIUM), eligibility check, alternate (QAS).
2. [ ] Part B: the MV and automatic rewrite, the region requirement, the DT, the freshness test, refresh costs.
3. [ ] Part C (optional): the interactive table and warehouse, with `lookup_load_test.py` against both
   warehouses. **Suspend the interactive warehouse immediately afterwards.**
4. [ ] `02_break_fix.sql`: the unlimited scale factor.
5. [ ] `03_prove.sql`, then fill in both worksheets, then `99_cleanup.sql`.

## Things to watch
- **Query Acceleration** sends the scan-heavy part of an eligible query to shared serverless compute, so a
  small warehouse can handle an occasional big scan. It helps big scans with selective filters or aggregations.
  It doesn't help small queries or queries whose time goes into joins and sorts. You pay per second of
  acceleration, up to the scale factor you set.
- **Materialized views** are kept current by Snowflake automatically, and the optimizer can use them **even when
  the query names the base table**. But they're single-table only: no joins, and only some aggregate functions.
- **Dynamic tables** can have joins and almost any SQL, and they refresh within a target lag. There's no
  automatic rewrite, though: queries must name the DT. Check `refresh_mode`: an incremental refresh is cheap,
  a full refresh rebuilds the whole table every time.
- **Interactive tables and interactive warehouses** are built for high-concurrency, low-latency lookups. They
  have limits: queries time out quickly, and they suit simpler query shapes.
  VERIFY availability, syntax and pricing in your region.
- **Hybrid tables** (Unistore) are for single-row reads **and writes** with row locking and indexes, such as an
  app that updates statuses. They aren't for analytics. VERIFY availability in your region (this account: AWS ap-northeast-1).

## Stretch goals
- Scale factor curve: run the QAS query at factors 1, 2, 4 and 8. Where does the gain stop paying?
- Point the dashboard tile at `TXN_2025` with a filter the MV can't satisfy (a column it doesn't have). Does the
  optimizer still use it?

## Notes
(write what you learn here)
