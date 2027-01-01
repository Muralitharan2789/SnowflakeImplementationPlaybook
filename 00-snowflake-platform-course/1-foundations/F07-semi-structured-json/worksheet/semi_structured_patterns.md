# Worksheet: Semi-structured Data Patterns

## 1. Landing pattern
| Layer | Object | Shape | Why |
|---|---|---|---|
| RAW | CARD_EVENTS_RAW | VARIANT + lineage | |
| CORE | CARD_EVENTS | typed view (later: dynamic table) | |
| CORE | CARD_EVENT_RULES | one row per array item | |

## 2. Snippets (copy-paste)
```sql
-- discover structure

-- typed extraction with safe casts

-- array to rows, keeping parents with empty arrays

```

## 3. Drift found in the break/fix
| Path | Before | After | Visible symptom | Fix in view |
|---|---|---|---|---|
| event_ts | | | | |
| merchant.mcc | | | | |
| amount.value | | | | |

## 4. Rules for the team
1. Paths are case-sensitive; a wrong path is NULL, not an error.
2.
3.
4.

## 5. Drift check (schedule it with the data quality lesson, `01-metadata-driven-data-quality`)
```sql
```
What threshold should alert? (e.g. MCC null rate > ___%)

## 6. View or table?
When I'd keep a view over VARIANT, and when I'd materialize typed columns:

>
