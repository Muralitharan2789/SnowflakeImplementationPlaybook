# P05c: Clustering Keys — decide, measure and cost it

**Time:** 4 hrs (including waiting for background clustering) | **Cost:** about 1.5-3 credits, part of it serverless | **Depends on:** week setup

## Ticket
> FinCore's transactions are filtered by **date** (dashboards) and by **account** (fraud, customer service).
> A new 2024 history table arrived in random order. Decide how to keep it well clustered: a sorted rewrite (what
> we do today) or a clustering key with automatic clustering. Measure both, cost both, and write the decision
> down. One key can't serve both access paths: say what happens to the one you don't pick.

### Acceptance criteria
1. You measured 3 query shapes (one day, one account for the year, one account for one month) on a random,
   a date-sorted and an account-sorted copy, and recorded % partitions scanned for each.
2. **Existing approach:** `TXN_2024_SORTED`, a sorted rewrite. **Alternate best approach:** `TXN_2024_AUTO`, a
   clustering key with automatic clustering, built from the same random data. Both reach under 5% partitions
   scanned for one day.
3. You loaded late, out-of-order data into both and recorded what each approach cost to recover: warehouse credits
   vs serverless clustering credits.
4. Break/fix: two bad clustering keys found, explained and removed.
5. `03_prove.sql` returns all `PASS`, and `worksheet/clustering_key_adr.md` is filled in.

## Skip Test (25 minutes, no docs, no AI)
1. Write the statement that adds a clustering key on `TXN_DATE`, and the one that pauses automatic clustering without removing the key.
2. A table is sorted by `(TXN_DATE, ACCOUNT_ID)` and each day fits in less than one micro-partition. Does the
   `ACCOUNT_ID` part help a query for one account in one month? Why?
3. Rank these keys from best to worst for a date-filtered table: `(TXN_TS)`, `(TXN_DATE)`, `(CHANNEL)`,
   `(ACCOUNT_ID, TXN_DATE)`, `(DATE_TRUNC('MONTH', TXN_DATE))`. One line each.
4. Where do you see how many credits automatic clustering spent on one table yesterday?
5. Give two situations where you would **not** add a clustering key to a 5 TB table.

Pass = all 5 correct (answers in `solutions/`). No fast-forward needed: later lessons don't use these tables.
Fill in the ADR from the sample numbers in the solutions.

## Steps
1. [ ] `01_lab.sql` section 1: build the random 2024 table and measure the 3 shapes.
2. [ ] Section 2: estimate the cost, then **start automatic clustering now**. It runs in the background while you do sections 3-5.
3. [ ] Section 3: the existing approach, a sorted rewrite. Measure.
4. [ ] Section 4: the other access path. Sort by account, and test a secondary key (`YOUR TURN 1`, `YOUR TURN 2`).
5. [ ] Section 5: late data arrives. What does each approach cost to recover? (`YOUR TURN 3`)
6. [ ] Section 6: come back to `TXN_2024_AUTO`. Depth, credits, measurements.
7. [ ] `02_break_fix.sql`: two bad keys.
8. [ ] `03_prove.sql`, fill in the ADR, then `99_cleanup.sql`. **This is important:** automatic clustering keeps spending until the tables are dropped.

## Things to watch
- **A clustering key doesn't sort the table straight away.** It asks Snowflake to keep re-sorting it in the
  background. That's serverless and is billed outside your warehouse and your resource monitor, so watch
  `AUTOMATIC_CLUSTERING_HISTORY`.
- **Cardinality:**
  - Too low, like `CHANNEL` with 5 values: nothing to prune.
  - Too high, like a timestamp or an id: expensive to maintain, often with no gain over the date.
  - Order columns from lower to higher cardinality.
- **The second column only helps if one value of the first column spans many micro-partitions.** Measure it.
- **Sorting on load is the cheapest clustering you'll ever get.** A key earns its cost when data arrives out of
  order **continuously** and nobody wants to schedule re-sorts.
- **Account lookups:** the alternate to an account-clustered copy is Search Optimization (P05d).

## Stretch goals
- Compare `SYSTEM$CLUSTERING_INFORMATION` for `(TXN_DATE)` vs `(DATE_TRUNC('MONTH', TXN_DATE))` on the random table.
  Which would cost less to maintain, and what would you lose?
- Re-run the cost estimate on the 100M-row `TXN` table. How does the cost scale with size?

## Notes
(write what you learn here)
