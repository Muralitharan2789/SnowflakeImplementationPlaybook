# Worksheet: Pruning Cheat Sheet (for developers)

## 1. Measured on FinCore (sorted TRANSACTIONS, ~100M rows)
| # | Filter | My prediction | PCT_SCANNED measured | Prunes? |
|---|---|---|---|---|
| F1 | `TXN_DATE = '2025-06-15'` | | | |
| F2 | `TXN_DATE BETWEEN month` | | | |
| F3 | `TO_CHAR(TXN_DATE,'YYYY-MM') = '2025-06'` | | | |
| F4 | `YEAR(TXN_DATE)=2025 AND MONTH(TXN_DATE)=6` | | | |
| F5 | `TXN_TS` range for one day | | | |
| F6 | `ACCOUNT_ID = 424242` | | | |
| F7 | dates supplied by a join | | | |

Unsorted vs sorted, single day: ___% vs ___%.

## 2. Coding standard (5 rules for the team)
1.
2.
3.
4.
5.

## 3. Keeping big tables well clustered
| Situation | What we do | Why |
|---|---|---|
| Initial load / migration | | |
| Daily appends in date order | | |
| One-off backfill | | |
| Regular late-arriving data on a multi-TB table | | |
| Point lookups on a non-sort column | (P05) | |

## 4. How to check (copy-paste)
```sql
CALL FINCORE_ADMIN.OPS.MEASURE_PRUNING($$<your query>$$);
SELECT SYSTEM$CLUSTERING_INFORMATION('<table>', '(<column>)');
```
