# P05f: Performance Clinic — ten sealed queries, 90 minutes

**Time:** 2 hrs (90 min clinic + grading + pair review) | **Cost:** about 0.5-1 credit | **Depends on:** P05a-P05e (P05d's Search Optimization must exist on `TXN_2025`)

## Ticket
> A client sends ten slow queries the evening before a steering meeting. You have 90 minutes. For each one:
> name the cause, write the fix (or say "leave it alone"), and be ready to prove it.

This lesson **cannot be skipped**: it is the test for the week.

### Acceptance criteria
1. All 10 cases are answered in `FINCORE_ADMIN.OPS.CLINIC_ANSWERS`, each with a cause code and, where needed, fixed SQL.
2. `02_grade.sql` scores **16/20 or better**. For each case:
   - 1 point for the right cause;
   - 1 point if the fix passes `PERF_COMPARE`: same result, at least 50% less work, no remote spill.
3. You swapped answers with a partner and reviewed one fix each, using the P05b checklist.
4. `worksheet/tuning_runbook.md` is filled in: your method, your evidence queries, your decision tree.

## Rules
- 90 minutes, starting when you run `01_clinic_setup.sql`. Use your worksheets from P05a-P05e and the Snowflake docs.
  **No AI help, and don't open `02_grade.sql` or `solutions/` before grading.**
- You may run, `EXPLAIN` or `DIAGNOSE` anything. You may route a query to another table **only if it returns
  exactly the same rows**.
- Cause codes (pick one per case):

| Code | Code | Code |
|---|---|---|
| `EXPLOSION` | `FUNCTION_ON_FILTER` | `EXPRESSION_JOIN` |
| `WINDOW_SORT` | `MULTI_SCAN` | `UNION_DEDUPE` |
| `ROW_BY_ROW_UDF` | `POINT_LOOKUP` | `NEEDLESS_DISTINCT` |
| `NONE` | | |

## Steps
1. [ ] Run `01_clinic_setup.sql`. The clock starts.
2. [ ] For each case in `CLINIC_CASES`: diagnose it, then fill in its `INSERT` in the answer template (section 2 of the setup script).
3. [ ] At 90 minutes, stop. Run `02_grade.sql`: it measures every before and after, and scores. About 15 minutes.
4. [ ] Pair review: swap answers, pick each other's weakest fix, and review it against the checklist.
5. [ ] Open `solutions/` for the cases you missed. Fill in the runbook.

## Things to watch
- One case is already fine. Recognising "leave it alone" is a skill. Over-tuning costs time and adds risk.
- Before you start rewriting, decide which group the case is in: capacity, data volume or bad SQL.
- Same result or it doesn't count. The grader re-runs both versions with `HASH_AGG(*)`.

## Notes
(write what you learn here)
