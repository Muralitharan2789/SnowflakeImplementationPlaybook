# Worksheet: Warehouse Sizing Sheet

Use your own measurements from the lab. Next to every number, note where it came from.

## 1. Scale-up test (same query, different sizes)
| Size | Elapsed s | GB spilled local / remote | Est. credits | Faster than the size below? |
|---|---|---|---|---|
| XS | | | | — |
| S | | | | |
| M | | | | |

Where did doubling the size stop halving the time?

>

## 2. Scale-out test (16 concurrent queries on FC_BI_WH)
| Setting | Clusters used | Avg queued s | Wall clock s | Est. credits |
|---|---|---|---|---|
| Max 1 cluster | | | | |
| Max 3 clusters, STANDARD | | | | |
| (stretch) Max 3, ECONOMY | | | | |

## 3. Decision guide (fill in from what you saw)
| Symptom | Evidence to check | First fix | Second fix |
|---|---|---|---|
| One query slow, spilling | | | |
| One query slow, no spill, scanning everything | | (see F03) | |
| Fast alone, slow at peak | | | |
| Warehouse busy but cheap queries | | | |
| Bill high, low usage | | | |

## 4. FinCore recommendation
| Warehouse | Size | Clusters | Policy | Auto-suspend | Reason (one line, with a number) |
|---|---|---|---|---|---|
| FC_LOAD_WH | | | | | |
| FC_TRANSFORM_WH | | | | | |
| FC_BI_WH | | | | | |
| FC_ADMIN_WH | | | | | |

## 5. What I'd tell the CFO (3 sentences)
>
