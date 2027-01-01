# Replacement Decision Matrix (running worksheet)

**Rule 5 of the playbook:** keep the existing approach, add the alternate best approach, and decide with evidence.
This file grows through the playbook: Performance week fills the first rows, P02 adds pipeline rows, and the
capstone uses it to answer the client question "should we use the new feature?".

Fill in the last three columns from **your own** measurements. Nothing counts as evidence until you measured it.

| # | Problem | Existing approach (keep) | Alternate best approach (add) | Use the alternate when | Stay with the existing when | My evidence (numbers + lesson) |
|---|---|---|---|---|---|---|
| 1 | Queries wait at peak | Scale up (bigger size) | Scale out (multi-cluster) | | | P05a: |
| 2 | Slow query | Bigger warehouse | Rewrite on the same size | | | P05b Q1: |
| 3 | Table loses clustering with late data | Sorted load / `INSERT OVERWRITE ... ORDER BY` | Clustering key + automatic clustering | | | P05c: |
| 4 | Selective lookups on a non-clustered column | Second copy sorted by that column | Search Optimization (targeted) | | | P05d: |
| 5 | Occasional big scan | Bigger warehouse for that job | Query Acceleration (with a ceiling) | | | P05e A: |
| 6 | Repeated aggregation that now needs a join | Materialized view | Dynamic table | | | P05e B: |
| 7 | High-concurrency, low-latency app lookups | Multi-cluster standard warehouse | Interactive table + interactive warehouse | | | P05e C: |
| 8 | App also writes single rows transactionally | (outside the analytics design) | Hybrid tables (design only) | | | P05e C (docs): |
| 9 | CDC pipeline misses its SLA / too much MERGE code | Streams + Tasks | Dynamic table | | | P02 (week 2) |
| 10 | Nightly full-rebuild CTAS job | Scheduled CTAS task | Dynamic table | | | P02 (week 2) |
| | (add your own) | | | | | |

## How to present one row to a client (30 seconds)
1. "Today you do **X**. It works, and here's when it's still the right choice: ..."
2. "For your case, **Y** does better: we measured ___ vs ___ on your data."
3. "It costs ___ per month, watched in ___. If ___ changes, we go back to X."
