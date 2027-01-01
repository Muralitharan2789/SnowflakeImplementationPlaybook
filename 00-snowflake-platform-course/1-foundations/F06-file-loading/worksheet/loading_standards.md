# Worksheet: Loading Standards Checklist

## 1. Stage and folder layout
```
@<db>.LANDING.<STAGE>/<source_system>/<entity>/<YYYY-MM-DD>/<files>
```
Why date folders? (think: reloads, COPY by path, retention)

>

## 2. File formats (one per contract)
| Name | Type | Key options | Used by |
|---|---|---|---|
| FF_CSV_GZ | CSV | | |
| FF_JSON | JSON | | |
| FF_PARQUET | PARQUET | | |

## 3. Error handling
| Option | Behaviour | When we use it |
|---|---|---|
| ABORT_STATEMENT | | |
| CONTINUE | | |
| SKIP_FILE / SKIP_FILE_n% | | |

Rule: `ON_ERROR = CONTINUE` is only allowed together with:
- [ ] rejects captured with `VALIDATE()` into `LOAD_REJECTS`
- [ ] a post-load check that fails the job when more than ___ rows are rejected

## 4. Idempotency
- Load metadata lasts ___ days. After that:
- `FORCE = TRUE` is allowed only when:
- How we reload one bad day safely:

## 5. Schema drift policy (from the break/fix)
| Change at source | What happens today | Our policy |
|---|---|---|
| New column at end (CSV) | | |
| Column order changed (CSV) | | |
| New field (JSON) | | |
| Type change | | |

My choice for FinCore (a / b / other) and why:

>

## 6. Lineage columns on every RAW table
| Column | Source |
|---|---|
| _SOURCE_FILE | |
| _SOURCE_ROW | |
| _LOADED_AT | |

## 7. File sizing guidance for source teams
- Target compressed size:
- Why:
