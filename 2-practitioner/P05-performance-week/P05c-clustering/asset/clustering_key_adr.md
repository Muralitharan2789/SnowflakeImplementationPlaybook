# ADR: Clustering for FINCORE transactions

**Status:** Proposed / Accepted | **Date:** | **Author:** | **Table:** `TRANSACTIONS` (and its yearly history tables)

## 1. Context
- Access paths and how often each runs: dashboards by date (___ per day), fraud and service lookups by account (___ per day).
- Data arrival: daily appends in date order, plus late or re-sent data (how often? how much?).
- Size: ___ rows, ___ GB, ___ micro-partitions. Partitions per day: ___.

## 2. Measurements (% partitions scanned)
| Table | One day (QD) | One account, year (QA) | One account, month (QDA) |
|---|---|---|---|
| Random order | | | |
| Sorted (TXN_DATE, ACCOUNT_ID) | | | |
| Sorted by ACCOUNT_ID | | | |
| Clustering key (TXN_DATE), after automatic clustering | | | |

My prediction for "does the ACCOUNT_ID part help QDA?": ____. What I measured: ____. Why:

## 3. Options and cost
| | Existing approach: sorted rewrite | Alternate best approach: clustering key + automatic clustering |
|---|---|---|
| Initial cost | ___ s on MEDIUM = ___ credits | estimate ___ / measured ___ credits (serverless) |
| Cost per late-data repair | ___ credits | ___ credits |
| Who runs it | a scheduled job we own | Snowflake, in the background |
| Shows up in | warehouse bill + resource monitor | AUTOMATIC_CLUSTERING_HISTORY (no resource monitor) |
| Risk | someone forgets the job; full rewrite each time | silent spend if the key is wrong or churn is high |

## 4. Decision
Key: `________`. Approach: existing / alternate, because ____.

Use the **alternate** (clustering key) when: ____.
Stay with the **existing** (sorted load or rewrite) when: ____.

The access path we did not optimise (account lookups) is served by: ____ (see P05d).

## 5. Keys we rejected and why
| Key | Why not |
|---|---|
| `(CHANNEL)` | |
| `(ACCOUNT_ID)` | |
| `(TXN_TS)` | |

## 6. Review trigger
Re-check this decision when: average depth > ___, monthly clustering credits > ___, or the query mix changes (___).
