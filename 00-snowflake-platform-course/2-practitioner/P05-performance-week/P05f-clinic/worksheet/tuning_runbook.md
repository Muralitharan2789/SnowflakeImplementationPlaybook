# Worksheet: Snowflake Tuning Runbook

Your method, written so a colleague, or you at 11 pm before a steering meeting, can follow it on any account.

## 1. The method (5 steps)
1. **Find:** the top-N report (`V_TOP_QUERY_PATTERNS_7D`, ranked by credits), or the query the user names.
2. **Diagnose:** `DIAGNOSE(query_id)` plus the Query Profile. Put the case in a group first: capacity, data volume or bad SQL.
3. **Choose:** the decision tree (P05e worksheet). Prefer the cheapest fix that works: rewrite, then prune, then precompute or accelerate, then size.
4. **Prove:** `MEASURE_QUERY` before and after, then `PERF_COMPARE`. It must show the same result and the saving.
5. **Cost and record:** warehouse credits plus serverless credits. Add a row to the replacement decision matrix if a new feature was used.

## 2. Evidence queries (copy-paste)
```sql
-- worst patterns this week
SELECT * FROM FINCORE_ADMIN.OPS.V_TOP_QUERY_PATTERNS_7D ORDER BY CREDITS DESC LIMIT 10;
-- one query
CALL FINCORE_ADMIN.OPS.DIAGNOSE('<query_id>');
SELECT * FROM TABLE(GET_QUERY_OPERATOR_STATS('<query_id>'));
-- before / after
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('<label>', $$<sql>$$);
CALL FINCORE_ADMIN.OPS.PERF_COMPARE('<before>', '<after>');
-- serverless costs
-- AUTOMATIC_CLUSTERING_HISTORY, SEARCH_OPTIMIZATION_HISTORY, QUERY_ACCELERATION_HISTORY,
-- MATERIALIZED_VIEW_REFRESH_HISTORY, DYNAMIC_TABLE_REFRESH_HISTORY
```

## 3. Clinic result
| Case | My cause | Right? | Fix passed? | What I'd do differently |
|---|---|---|---|---|
| C01 | | | | |
| C02 | | | | |
| C03 | | | | |
| C04 | | | | |
| C05 | | | | |
| C06 | | | | |
| C07 | | | | |
| C08 | | | | |
| C09 | | | | |
| C10 | | | | |

Score: ___ / 20.

## 4. My top 5 lessons from the week
1.
2.
3.
4.
5.

## 5. What I'd tell a client in the first performance meeting
-
-
-
