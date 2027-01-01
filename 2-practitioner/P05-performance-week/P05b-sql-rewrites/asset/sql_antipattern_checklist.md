# Asset: SQL Anti-pattern Checklist (code review)

Use this in every pull request that touches SQL. Each line comes from a measured FinCore case.

## 1. Measured on FinCore (XS warehouse)
| # | Anti-pattern | MB before | MB after | Elapsed before | Elapsed after | Verdict |
|---|---|---|---|---|---|---|
| Q1 | Join on a non-unique key, patched with DISTINCT | | | | | |
| Q2 | Function on the filter column | | | | | |
| Q3 | Window sort to keep one row per key (QUALIFY: ___ / MAX_BY: ___) | | | | | |
| Q4 | Same table scanned N times + UNION | | | | | |
| Q5 | Join on expressions over the big table's columns | | | | | |
| Q6 | Row-by-row Python UDF for simple logic | | | | | |

## 2. Existing vs alternate approach
| Situation | Existing approach (keep) | Alternate best approach | Use the alternate when | Stay with existing when |
|---|---|---|---|---|
| Slow query | Bigger warehouse | Rewrite on the same size | | |

Q1 cost per run: original on XS ____ credits, original on MEDIUM ____ credits, rewrite on XS ____ credits.

## 3. Review checklist (tick each in the PR)
- [ ] Filters are plain comparisons on stored columns (no `TO_CHAR`, `YEAR()`, casts on the big table's columns).
- [ ] Every join key is unique on at least one side, or each side is aggregated to the join grain first.
- [ ] No `DISTINCT` added to "fix" duplicate rows without finding the cause.
- [ ] One pass per table: no `UNION` of the same table with different filters. `UNION ALL` when the branches can't overlap.
- [ ] Joins convert the small side's types, never the big side's.
- [ ] "Latest row per key" uses `MAX_BY` or `QUALIFY`, with the sort key decided on purpose.
- [ ] No Python/Java UDF for logic that a `CASE` can express. SQL UDFs are fine because they are inlined.
- [ ] A condition on the right-hand table of a `LEFT JOIN` is in `ON`, not `WHERE`, unless you really mean an inner join.
- [ ] The PR shows `PERF_COMPARE` output: `SAME_RESULT = TRUE`, plus the saving.

## 4. What the optimizer already does (don't "fix" these)
-
-
