# Asset: Lookup Decision Tree (Search Optimization vs clustering vs copies vs materialized views)

## 1. Measured on FinCore (`TXN_2025`, ~33M rows, sorted by date)
| Lookup | Base % scanned | Account copy % | Search Optimization % | Helped? Why / why not |
|---|---|---|---|---|
| L1 one account | | | | |
| L2 reference fragment | | n/a | | |
| L3 device id in JSON | | n/a | | |
| L4 5 accounts (IN) | | | | |
| L5 CHANNEL = 'UPI' | | n/a | | |
| L6 '%SWIGGY%' (10%) | | n/a | | |
| L7 email on CUSTOMERS | | n/a | not added | |
| Date dashboard | | n/a | | |

## 2. Cost
| | Existing approach: account-sorted copy | Alternate best approach: Search Optimization |
|---|---|---|
| Build | ___ s on MEDIUM | estimate ___ / actual ___ credits (serverless) |
| Storage | ___ GB (full copy) | ___ GB (access path) |
| Keeping it current | stream + task / DT we build and monitor | automatic, ___ credits/month (estimate) |
| Covers | one access path (account) | every configured target (account, reference, device) |
| Apps must change? | yes (query the copy) | no |

## 3. Decision tree (for a selective filter that doesn't prune)
```
Is the filter on the table's sort/clustering column?
  yes -> it already prunes. Check it isn't wrapped in a function (P05b).
  no  -> Does the filter usually return few rows (a "needle")?
          no  -> Search Optimization won't help. Consider: pre-aggregation (MV/DT, P05e),
                 QAS for big scans (P05e), or a bigger warehouse.
          yes -> Is the table big (hundreds+ partitions)?
                  no  -> do nothing; full scan is cheap.
                  yes -> Is this THE main access path for the table?
                          yes -> clustering key / sorted load on it (P05c)
                          no  -> Search Optimization on exactly that target (EQUALITY / SUBSTRING / VARIANT field)
```

## 4. Existing vs alternate approach
| Situation | Existing approach (keep) | Alternate best approach | Use the alternate when | Stay with existing when |
|---|---|---|---|---|
| Point lookups on a non-clustered column | Copy sorted by that column | Search Optimization | | |

## 5. Rules for the team
1. Estimate first: `SYSTEM$ESTIMATE_SEARCH_OPTIMIZATION_COSTS` before every `ADD SEARCH OPTIMIZATION`.
2. Always use `ON <method>(<target>)`. Never the whole table.
3. Don't wrap optimized columns in functions. Put the function on the literal or normalise the data on load.
4. Review `SEARCH_OPTIMIZATION_HISTORY` monthly. Drop targets nobody searches.
5.
