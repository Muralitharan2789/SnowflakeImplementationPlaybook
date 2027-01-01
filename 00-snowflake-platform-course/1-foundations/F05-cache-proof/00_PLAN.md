# F05: Cache Proof

**Time:** 1.5 hrs | **Cost:** about 0.2 credits | **Depends on:** F03

## Ticket
> FinCore's BI lead asks: "Why is the same dashboard instant sometimes and slow other times? And why does our
> executive tile never get faster?" Show them, with query evidence, which of Snowflake's three caches answered each
> query, and fix the tile.

### Acceptance criteria
1. Evidence of a **metadata** answer: a query that returned results while its warehouse stayed suspended.
2. Evidence of a **result cache** hit: a repeat query with 0 bytes scanned, and a table of which changes break reuse (predicted, then measured).
3. Evidence of the **warehouse (local disk) cache**: the same query cold vs warm, with percentage scanned from cache.
4. The executive tile (break/fix) reuses results on repeat runs while still meaning "last 30 days".
5. `03_prove.sql` returns all `PASS`.

## Skip Test (15 minutes, no docs, no AI)
1. Name the 3 caches. For each: where it lives, how long it lasts, what clears it, and whether it needs a running warehouse.
2. Which of these can be reused from the result cache on a repeat run: a query with `CURRENT_TIMESTAMP()`, one with `CURRENT_DATE()`, one run by a different role with the same privileges, and one where the table had a row inserted in between?
3. A BI warehouse with `AUTO_SUSPEND = 60` feels slow every morning. Explain why, using caches, and give two options.

Pass = all correct. Answers: `solutions/`. F05 creates nothing later lessons need, so there's no fast-forward.

## Steps
1. [ ] `01_lab.sql` section 1: metadata cache.
2. [ ] Section 2: result cache + the "what breaks reuse" experiments (`YOUR TURN 1`).
3. [ ] Section 3: warehouse cache, cold vs warm (`YOUR TURN 2`).
4. [ ] `02_break_fix.sql`: the executive tile.
5. [ ] `03_prove.sql`. All `PASS`.
6. [ ] Fill in `worksheet/cache_explainer.md`. Then run `99_cleanup.sql`.

## Things to watch
- **Result cache**: lives in the cloud services layer, lasts 24 hours (extended on each reuse, up to 31 days), and is free. It's lost when the underlying data changes.
- **Warehouse cache**: the local SSD of the running warehouse. It's lost when the warehouse suspends. That's the trade-off behind `AUTO_SUSPEND`.
- **Metadata**: `COUNT(*)`, `MIN`, `MAX` on whole tables can be answered from micro-partition metadata, with no warehouse.
- **Don't benchmark with the result cache on.** You did this right in F02. Now you know why.

## Stretch goals
- Use `RESULT_SCAN` to post-process a previous query's result without re-running it. When is that useful in an ops script?
- Find out whether result reuse works across users who share the same role.

## Notes
(write what you learn here)
