# F04: Recovery Drills (Time Travel, UNDROP, Zero-Copy Cloning)

**Time:** 2 hrs | **Cost:** about 0.3 credits + a little Time Travel storage | **Depends on:** F03

## Ticket
> 02:10 on a Saturday. A support engineer ran bad statements against FinCore's raw layer: wrong updates, a delete
> and a dropped table. Restore everything exactly as it was, with no backups and no downtime for readers. Then
> set retention per layer so we can survive this next time, and give developers a full copy of RAW
> that costs nothing until they change it.

### Acceptance criteria
1. Time Travel retention set: `FINCORE_RAW` 7 days, `FINCORE_CORE` 30, `FINCORE_ANALYTICS` 7, `FINCORE_ADMIN` 1.
2. Guided incidents (lab) restored: a bad UPDATE (clone + swap) and a dropped table (UNDROP, including the "name already taken" trap).
3. Unguided incident (break/fix) restored: TRANSACTIONS matches the baseline exactly, and BRANCHES has all 200 rows and all columns.
4. You created a zero-copy clone of `FINCORE_RAW` and showed with metadata how much storage it owns before and after a change.
5. `03_prove.sql` returns all `PASS`.

## Skip Test (20 minutes, no docs, no AI)
1. A table was updated wrongly 25 minutes ago by a statement whose id you don't know. Find the statement and restore the table to just before it, keeping the table name.
2. `DROP TABLE X` happened, then someone created a new empty `X`. Get the original back without losing the new one.
3. Write the statement that clones a whole database as it was 2 hours ago. What does the clone cost on day 1?
4. Transient vs permanent table: what's the difference in Time Travel and Fail-safe, and where would you use transient in FinCore?

Pass = all 4 working, then run `90_fast_forward.sql`. Answers: `solutions/`.

## Steps
1. [ ] `01_lab.sql` section 1: retention per layer (`YOUR TURN 1`).
2. [ ] Section 2: incident A, the bad UPDATE. Find it, then restore it with clone + swap.
3. [ ] Section 3: incident B, the dropped table and the UNDROP trap (`YOUR TURN 2`).
4. [ ] Section 4: dev clone and its storage (`YOUR TURN 3`).
5. [ ] `02_break_fix.sql`: the Saturday incident. No hints in the file; the restore is yours.
6. [ ] `03_prove.sql`. All `PASS`.
7. [ ] Fill in `worksheet/recovery_runbook.md`. Then run `99_cleanup.sql`.

## Things to watch
- **Time Travel is your first line of defence; Fail-safe is not.** Fail-safe (7 days after Time Travel ends, permanent tables only)
  can only be recovered by Snowflake Support and you can't query it. Plan as if it doesn't exist.
- **Retention costs storage.** Every changed or deleted micro-partition is kept for the retention period. A table rewritten
  daily with 90-day retention keeps ~90 copies. Choose per layer.
- **A clone is metadata until someone changes it.** After that, changed partitions belong to the clone and are billed to it.
- **Cloning a database copies the child objects' grants, but not the grants on the database itself.**
- **`SWAP WITH` is atomic.** Readers see the old table or the new one, never a half-restored one.

## Stretch goals
- Restore only the affected rows with a `MERGE` from `... BEFORE(STATEMENT => ...)` instead of swapping the whole table. When is that better?
- Undrop a whole schema. What happens to the tables inside it?

## Notes
(write what you learn here)
