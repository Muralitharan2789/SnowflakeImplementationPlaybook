# Worksheet: "Why is my dashboard fast sometimes?" (one-pager for BI teams)

## 1. The three caches (fill in from your evidence)
| Cache | Lives where | Lasts | Cleared by | Needs a running warehouse? | FinCore evidence (query id / numbers) |
|---|---|---|---|---|---|
| Metadata | | | | | |
| Result | | | | | |
| Warehouse (local disk) | | | | | |

## 2. What breaks result reuse (predicted vs measured)
| Variation | My prediction | Measured (bytes scanned) | Reused? |
|---|---|---|---|
| A. whitespace / case | | | |
| B. different role | | | |
| C. data changed | | | |
| D. CURRENT_TIMESTAMP() | | | |
| E. CURRENT_DATE() | | | |

## 3. Cold vs warm warehouse
| Run | % scanned from cache | Elapsed s |
|---|---|---|
| Cold | | |
| Warm | | |

## 4. Rules for BI developers
1.
2.
3.

## 5. The executive tile fix
Before:
```sql
```
After:
```sql
```
Why it works (one sentence):
