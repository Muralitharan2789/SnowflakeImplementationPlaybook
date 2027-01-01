# F02: Warehouse Sizing

**Time:** 3 hrs | **Cost:** about 1.5-2.5 credits | **Depends on:** F01

## Ticket
> FinCore's CFO says: "Dashboards crawl at 9am when everyone logs in, and the nightly job costs too much.
> The vendor says just buy bigger warehouses." Find out with evidence what size and scaling settings each workload needs.

### Acceptance criteria
1. You ran the same heavy query on XS, S and M and recorded runtime, spill and estimated credits for each.
2. You load-tested `FC_BI_WH` with 16 concurrent queries at max 1 cluster and at max 3 clusters, and can show the queuing difference.
3. You fixed the nightly "last transaction per account" job **without** a bigger warehouse, and can prove it's cheaper.
4. `03_prove.sql` returns all `PASS`.
5. `worksheet/warehouse_sizing_sheet.md` filled in with your measured numbers.

## Skip Test (20 minutes, no docs, no AI)
1. A query takes 8 minutes on S and spills 40 GB to remote storage. What two things do you check, and what are your options in order?
2. 60 analysts hit one XS warehouse at 9am; each query takes 4 s alone but 40 s at peak. Write the `ALTER WAREHOUSE` you'd run and explain STANDARD vs ECONOMY.
3. Write a query showing, for your own last 20 queries: warehouse size, elapsed seconds, queued seconds, and GB spilled locally and remotely.
4. A warehouse runs 30 queries of 5 seconds each, spread evenly over an hour, with `AUTO_SUSPEND = 600`. Roughly how many credits does an XS burn in that hour, and what would `AUTO_SUSPEND = 60` change?

Pass = all 4 correct (answers in `solutions/`). Then do the lesson worksheet: run sections 1-4 of the lab for real numbers (40 min). `90_fast_forward.sql` creates the warehouses only; it creates no query history, so `03_prove.sql` will show FAIL for C1-C3 on the fast-forward route. That's expected.

## Steps
1. [ ] `01_lab.sql` section 1: create XS/S/M test warehouses.
2. [ ] Section 2: run the heavy query on each size. Fill `YOUR TURN 1` (cost calculation).
3. [ ] Section 3: concurrency test. Set up Python once:
   ```bash
   pip install "snowflake-connector-python>=3.6"
   # uses the 'fincore' connection in ~/.snowflake/connections.toml (see HOW_TO_USE.md, "Python scripts");
   # run from the folder that contains 00-snowflake-platform-course
   python 00-snowflake-platform-course/1-foundations/F02-warehouse-sizing/concurrency_test.py --connection fincore --n 16 --tag F02_CONC_1C
   ```
   Then switch to 3 clusters and re-run with `--tag F02_CONC_3C`. Fill `YOUR TURN 2`.
4. [ ] Section 4 (optional, `-- VERIFY`): Gen1 vs Gen2 comparison (the FC_ warehouses here are already Gen2).
5. [ ] `02_break_fix.sql`: the nightly job.
6. [ ] `03_prove.sql`. All `PASS`.
7. [ ] Fill in `worksheet/warehouse_sizing_sheet.md`. Then run `99_cleanup.sql`.

## Things to watch
- **Turn off the result cache** for every test (`USE_CACHED_RESULT = FALSE`), or the second run costs nothing and proves nothing.
- **The first run on a freshly resumed warehouse is "cold"** (empty local cache). Compare cold to cold.
- **Doubling size doubles the per-hour rate.** If the runtime halves, the cost is the same and you get results faster.
  If it doesn't halve, you're paying for nothing. Find where your query stops scaling.
- **Bigger warehouses fix slow queries. More clusters fix queuing.** These are different problems; the ticket has both.
- **Spilling** (to local, then remote storage) means the warehouse ran out of memory. Remote spill is the expensive kind.

## Stretch goals
- Re-run the concurrency test with `SCALING_POLICY = 'ECONOMY'`. When would a bank accept the extra queuing?
- Find `MAX_CONCURRENCY_LEVEL` and `STATEMENT_QUEUED_TIMEOUT_IN_SECONDS`. Which one stops a runaway BI tool from queuing forever?

## Notes
(write what you learn here)
