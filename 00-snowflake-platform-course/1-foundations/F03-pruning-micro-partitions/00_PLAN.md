# F03: Micro-partitions and Pruning

**Time:** 2.5 hrs | **Cost:** about 1-1.5 credits | **Depends on:** F01

## Ticket
> The fraud team's "transactions for one day" query scans the whole 100M-row table every time. Make date-filtered
> queries scan under 5% of the table, keep it that way when late data arrives, and explain to the team which
> WHERE clauses defeat pruning.

### Acceptance criteria
1. `FINCORE_RAW.CORE_BANKING.TRANSACTIONS` exists and a single-day query scans **under 5%** of its partitions.
2. You measured pruning for 7 different filters and recorded them in the lesson worksheet (predict first, then measure).
3. After the late-data backfill (break/fix), single-day queries are back under 5%.
4. `03_prove.sql` returns all `PASS`.

## Skip Test (20 minutes, no docs, no AI)
1. Without opening Snowsight's Query Profile, write SQL that returns "partitions scanned" and "partitions total" for the last query you ran.
2. Write the call that returns how well a table is clustered on `TXN_DATE`. Which number in its output matters most?
3. Of these filters on a table sorted by `TXN_DATE`, which prune well and which don't? (a) `TXN_DATE = '2025-06-15'`
   (b) `TO_CHAR(TXN_DATE,'YYYY-MM') = '2025-06'` (c) `TXN_TS >= '2025-06-15' AND TXN_TS < '2025-06-16'` (d) `ACCOUNT_ID = 42`
4. A 2-billion-row table is in random order. Cheaper to sort once: `CLUSTER BY` + automatic clustering, or a sorted CTAS / `INSERT OVERWRITE`? When would you pick the other one?

Pass = all correct, then run `90_fast_forward.sql` (8-12 min). Answers: `solutions/`.

## Steps
1. [ ] `01_lab.sql` section 1: copy the source table as-is (random order) and measure a single-day query.
2. [ ] Section 2: create the `MEASURE_PRUNING` helper and read `SYSTEM$CLUSTERING_INFORMATION`.
3. [ ] Section 3: build the sorted table (`YOUR TURN 1`) and measure again.
4. [ ] Section 4: predict, then measure 7 filters (`YOUR TURN 2`). Fill the table in the lesson worksheet.
5. [ ] `02_break_fix.sql`: late data arrives in random order.
6. [ ] `03_prove.sql`. All `PASS`.
7. [ ] Fill in `worksheet/pruning_cheatsheet.md`. Then run `99_cleanup.sql`.

## Things to watch
- **Snowflake has no indexes or partitions you define.** It keeps min/max per column for every micro-partition
  (50-500 MB uncompressed) and skips partitions whose range can't match. Pruning only works if similar values are stored together.
- **Data arrives in the order you load it.** Sorting it at load time is the cheapest "clustering" you'll ever get.
- **Wrapping the column in a function can stop pruning.** Measure it; don't guess.
- **Resizing a warehouse for one heavy statement is normal.** Resize up, run, resize down. Billing follows the size per second.

## Stretch goals
- Read `SYSTEM$CLUSTERING_INFORMATION` for `(ACCOUNT_ID)` on the sorted table. Why is a point lookup on `ACCOUNT_ID` still a full scan, and what will fix it? (P05: Search Optimization.)
- Run `SYSTEM$ESTIMATE_AUTOMATIC_CLUSTERING_COSTS` on the unsorted table, if it's available in your account (`-- VERIFY`).

## Notes
(write what you learn here)
