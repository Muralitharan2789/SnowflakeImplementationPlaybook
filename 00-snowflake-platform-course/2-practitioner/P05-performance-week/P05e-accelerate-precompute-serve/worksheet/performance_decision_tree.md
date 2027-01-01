# Worksheet: Performance Decision Tree

One page to answer "it's slow, what do we do?" in front of a client. Every branch points to a lesson where you
measured it on FinCore.

```
1. Is it WAITING (queued) rather than running?                      (P05a: DIAGNOSE, QUEUED_OVERLOAD_TIME)
     yes -> scale OUT: multi-cluster / separate warehouse. Check MAX_CONCURRENCY_LEVEL.
     no  -> 2

2. Is the SQL doing needless work?                                    (P05b)
     row explosion / DISTINCT patch       -> aggregate to join grain first
     function on filter / expression join -> plain predicates; convert the small side
     same table scanned N times           -> one pass (CASE + GROUPING SETS)
     row-by-row UDF                       -> SQL CASE (or SQL UDF)
     -> rewrite, prove with PERF_COMPARE, then re-check. Still slow? -> 3

3. Is it scanning partitions it shouldn't?                            (F03, P05c, P05d)
     filter on the main access path (e.g. date)  -> sorted load (existing) / clustering key (alternate)
     selective lookup on another column         -> Search Optimization on that target
     not selective (most partitions match)      -> 4

4. Is it the SAME aggregation over and over?                          (P05e Part B)
     single table, want transparent use         -> materialized view (existing)
     needs joins / complex SQL, lag is OK       -> dynamic table (alternate)
     identical query, data unchanged            -> result cache already handles it (F05)

5. Is it an occasional BIG scan on a small warehouse?                 (P05e Part A)
     eligible per SYSTEM$ESTIMATE_QUERY_ACCELERATION -> QAS with a ceiling (alternate)
     not eligible / runs all day                     -> bigger size for that workload (existing)

6. Is it MANY tiny lookups from an app at high concurrency?            (P05e Part C)
     read-only, strict latency                  -> interactive table + interactive warehouse (alternate)
     also writes single rows                    -> hybrid tables (design)
     moderate, varied queries                   -> multi-cluster standard warehouse (existing)

7. Nothing above? It is a big job. Size up, measure credits per run, and write it down (F02).
```

## My numbers (FinCore, XS unless stated)
| Case | Existing approach: result | Alternate approach: result | Winner and why |
|---|---|---|---|
| Big scan | MEDIUM: ___ s, ___ credits | XS + QAS (factor __): ___ s, ___ credits | |
| Daily tile | MV: ___ MB, rewrite proved? | — | |
| Region tile | MV not possible | DT: ___ MB, refresh mode ___ | |
| App lookups | BI multi-cluster: p95 ___ ms | Interactive: p95 ___ ms (or design-only) | |

## Platform rules I'd set
1. QAS:
2. MVs:
3. DTs:
4. Interactive / hybrid:
