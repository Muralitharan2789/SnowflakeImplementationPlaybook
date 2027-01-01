# Worksheet: Data Recovery Runbook

## 1. Retention policy
| Layer | Retention days | Reason | Rough storage impact |
|---|---|---|---|
| RAW | 7 | | |
| CORE | 30 | | |
| ANALYTICS | 7 | | |
| ADMIN | 1 | | |
| Staging / work tables | transient, 0-1 | | |

## 2. Recovery decision table
| What happened | First check | Restore method | SQL (template) |
|---|---|---|---|
| Bad UPDATE/DELETE, no good writes since | | Clone BEFORE + SWAP | |
| Bad UPDATE/DELETE, good loads ran since | | Side table + MERGE | |
| Table dropped | | UNDROP | |
| Table dropped and name reused | | RENAME + UNDROP | |
| Schema or database dropped | | | |
| Beyond the retention period | | Fail-safe via Support (no guarantee on time) | |

## 3. Finding the bad statement
```sql
-- last 7 days, real-time

-- older than 7 days (up to 45 min delay)

```

## 4. Incident timeline (from the break/fix)
| Time | Event / action | Evidence (query id, row counts) |
|---|---|---|
| | Incident detected | |
| | Statements identified | |
| | TRANSACTIONS restored | |
| | BRANCHES restored | |
| | Verified against baseline | |

Time to restore: ___ minutes. What would have made it faster?

>

## 5. Developer copies (zero-copy clone)
- Command:
- Storage owned right after cloning:
- Storage owned after deleting one month in the clone, and why:
- Grants: what's copied, what isn't:
