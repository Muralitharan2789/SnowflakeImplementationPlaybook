# P05d: Search Optimization — fraud lookups across 33M rows

**Time:** 4 hrs | **Cost:** about 1.5-3 credits (mostly the serverless build) | **Depends on:** week setup

## Ticket
> Fraud investigators look up a single account, a UPI reference fragment, or a device id inside JSON,
> across a year of transactions (`TXN_2025`, about 33M rows, sorted by date for the dashboards). Every lookup
> scans the whole table. Make lookups prune to almost nothing **without** changing the date order the
> dashboards depend on. Show the cost, and show where it does **not** help, so nobody turns it on everywhere.

### Acceptance criteria
1. Baseline: 7 lookups (L1-L7) measured on the date-sorted table.
2. **Existing approach:** a second copy sorted by account (`TXN_2025_BY_ACCT`), measured. Its storage and
   "keep it in sync" cost are written down.
3. **Alternate best approach:** Search Optimization on exactly three targets, with the cost estimated **before** enabling:
   - `EQUALITY(ACCOUNT_ID)`
   - `SUBSTRING(TXN_REFERENCE)`
   - `EQUALITY(META:device.id)`

   After that:
   - L2, a unique reference, scans about 1 partition.
   - L1 and L3, one account or device, scan at least 4x fewer partitions than before: only the partitions that
     hold that account's rows.
   - L4 (5 accounts) improves less, L5-L6 don't improve, and you can explain each case.
4. Build credits from `SEARCH_OPTIMIZATION_HISTORY` and storage from `SHOW TABLES` are recorded.
5. Break/fix: a whole-table Search Optimization is scoped down to what's searched, and a function-wrapped lookup is fixed.
6. `03_prove.sql` returns all `PASS`, and `worksheet/lookup_decision_tree.md` is filled in.

## Skip Test (25 minutes, no docs, no AI)
1. Write the statement that adds Search Optimization for equality lookups on `ACCOUNT_ID` and substring searches
   on `TXN_REFERENCE`, and the call that estimates its cost first.
2. Which of these will Search Optimization speed up, and why?
   - (a) `ACCOUNT_ID = 42`
   - (b) `CHANNEL = 'UPI'`
   - (c) `TXN_REFERENCE LIKE '%SWIGGY%'` (10% of rows match)
   - (d) `UPPER(TXN_REFERENCE) = 'UPI/X/Y'`
   - (e) `META:device.id::STRING = 'DEV1'`
3. Search Optimization or a clustering key for account lookups on a table that is clustered by date? Give the reason.
4. How do you see whether the build has finished, and what it cost?
5. A 1M-row customer table (about 10 micro-partitions) gets email lookups. Would you add Search Optimization?

Pass = all 5 correct (answers in `solutions/`). Then run `90_fast_forward.sql`: the clinic (P05f) uses Search
Optimization on `TXN_2025`.

## Steps
1. [ ] `01_lab.sql` section 1: baseline lookups L1-L7.
2. [ ] Section 2: existing approach, a copy sorted by account. Measure and note its cost (`YOUR TURN 1`).
3. [ ] Section 3: estimate, then add Search Optimization (`YOUR TURN 2`). Wait for the build to reach 100%.
4. [ ] Section 4: re-measure L1-L7. Where did it help, where not, and why?
5. [ ] Section 5: what it costs, and how to see it.
6. [ ] `02_break_fix.sql`: whole-table Search Optimization plus a wrapped lookup.
7. [ ] `03_prove.sql`. All `PASS`. Fill in the decision tree.

## Things to watch
- **Search Optimization keeps a "search access path":** a serverless index-like structure that tells Snowflake
  which micro-partitions *might* contain a value. It speeds up **selective** lookups: few rows, in few partitions.
- **It helps** equality and `IN` filters, substring/`LIKE`/`REGEXP` patterns of 5 or more characters, and fields
  inside VARIANT. Geo and full-text are also supported (VERIFY full-text in your region).
  **It doesn't help** filters that match rows in most partitions (like `CHANNEL = 'UPI'`), or columns wrapped in
  a function the access path doesn't know.
- **Cost has three parts:**
  - the build, once
  - storage for the access path
  - maintenance whenever the table changes

  All of it is serverless, so it isn't covered by your resource monitor.
- **Target only what's searched.** `ADD SEARCH OPTIMIZATION` with no `ON` clause covers equality on every column.
  That's easy to type and expensive to keep.
- **Small tables don't need it.** If a full scan reads 10 partitions, there is nothing to save.
- **What matters is how many partitions the matches sit in, not how many rows match.** One account has about 22
  transactions a year, on 22 different days, so in a date-sorted table they sit in about 20 partitions. Search
  Optimization can skip every other partition, but it still has to read those 20. A unique reference sits in one
  partition. This is exactly where the account-sorted copy (the existing approach) still wins, and you'll measure it.

## Stretch goals
- Full-text: `ADD SEARCH OPTIMIZATION ON FULL_TEXT(TXN_REFERENCE)` and `SEARCH(TXN_REFERENCE, 'MULE')`. VERIFY availability.
- Join lookups: does Search Optimization help `FRAUD_ALERTS f JOIN TXN_2025 t ON t.ACCOUNT_ID = f.account` when
  there are only a few alert accounts? Measure it.

## Notes
(write what you learn here)
