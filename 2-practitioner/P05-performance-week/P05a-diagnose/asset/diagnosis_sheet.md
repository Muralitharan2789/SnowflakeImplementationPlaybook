# Asset: Query Diagnosis Sheet

Use it on any account: **symptom -> profile signal -> likely cause -> first fix.**
Bring it to every performance review with a client.

## 1. The six causes of a "slow query" (check in this order)
| # | Cause | Signal (where to look) | Threshold I use | First fix | Second fix |
|---|---|---|---|---|---|
| 1 | Queued | `QUEUED_OVERLOAD_TIME` vs `EXECUTION_TIME` (history) | | Scale out / separate workload | Check `MAX_CONCURRENCY_LEVEL` |
| 2 | Remote spill | `BYTES_SPILLED_TO_REMOTE_STORAGE` > 0 | | Reduce rows before join/sort | One size up |
| 3 | Row explosion | Join `output_rows / input_rows` (operator stats) | | Fix keys / aggregate before join | — |
| 4 | No pruning | partitions scanned / total (TableScan) | | Plain filter on sort column (P05b) | Clustering (P05c) or SOS (P05d) |
| 5 | Local spill | `bytes_spilled_local_storage` | | Rewrite | One size up |
| 6 | Compilation | `COMPILATION_TIME` vs elapsed | | Simplify SQL / views | Materialize |
| — | Just a big job | none of the above | | QAS (P05e) | Size up |

## 2. FinCore workload: my diagnosis
| Query | DIAGNOSE verdict | Top operator | Key number | My explanation (one line) |
|---|---|---|---|---|
| W1 daily totals | | | | |
| W2 month as string | | | | |
| W3 branch vs loans | | | | |
| W4 last txn per account | | | | |
| W5 fraud alerts | | | | |

## 3. CFO dashboard case
| | Broken | Fixed |
|---|---|---|
| Avg elapsed s | | |
| Avg queued s | | |
| Avg exec s | | |
| Clusters used | | |

Would MEDIUM have fixed it? (answer with numbers)

Root cause:

## 4. Existing vs alternate approach
| Situation | Existing approach (keep) | Alternate best approach | Use the alternate when | Stay with existing when |
|---|---|---|---|---|
| Queries wait at peak | Scale up (bigger size) | Scale out (multi-cluster) | | |

## 5. Where the data comes from
| Need | Source | Delay |
|---|---|---|
| Investigating right now | `INFORMATION_SCHEMA.QUERY_HISTORY*` | immediate, 7 days |
| Weekly worst-N, account-wide | `ACCOUNT_USAGE.QUERY_HISTORY` | up to 45 min, 365 days |
| Credits per query | `ACCOUNT_USAGE.QUERY_ATTRIBUTION_HISTORY` | up to 8 h |
| Inside one query | `GET_QUERY_OPERATOR_STATS(query_id)` | immediate, 14 days |
