# Lesson 8: Cortex Search

**You will build:** the search service that every later lesson uses.
**File:** [08-cortex-search.sql](08-cortex-search.sql) · **Time:** about 30 minutes · **Edition:** any

## Why

In Lesson 7 you built search by hand. It works for 20 chunks. In a real shop you also need an index for
speed, updates when documents change, keyword search for codes, and better ordering.
**Cortex Search** does all four with one SQL statement.

## See it

```
                       +--> keyword search  ("E-31" is written here)  --+
 question ------------>|                                                |--> join --> rerank --> top 5
                       +--> vector search   (similar meaning)         --+
                                  HELP_SEARCH keeps itself up to date from DOC_CHUNKS
```

| Search type | Finds | Misses |
|---|---|---|
| **Keyword** | Exact words, codes, product names | Other words for the same thing |
| **Vector** | Meaning | Exact codes |
| **Hybrid** (both) | Both | Very little. This is the default here |

**Reranking** is a second, slower and more careful look at the best matches. The first search is quick and
finds candidates; the reranker puts them in the right order.

### Who creates the embeddings?

| | Managed (we use this) | Self-managed |
|---|---|---|
| Who | Snowflake, from your text column | You, stored in a `VECTOR` column |
| Good for | Almost everybody | Your own embedding model, or vectors you already have |
| Your work | None | Keep the vectors up to date yourself |

> **If you know Databricks:** Vector Search there asks you to choose an *endpoint type* (standard or
> storage-optimised) and a sync mode. Cortex Search has no endpoint to choose. `TARGET_LAG` plays the
> part of the sync mode.

## Build it

Run [08-cortex-search.sql](08-cortex-search.sql): create the service, search, filter, compare the order
with and without reranking, add a new text, and refresh.

You can also open it in Snowsight: **AI & ML → Cortex Search → HELP_SEARCH**, and type questions there.

## Check it

- "water comes out very slowly" finds the E-27 section.
- "E-31" finds the E-31 section first.
- After the refresh, "plant based milk" finds the oat milk text.

## Common mistakes

| Mistake | Fix |
|---|---|
| A filter on a column that is not in `ATTRIBUTES` | Add the column to `ATTRIBUTES` and create the service again |
| `TARGET_LAG = '1 minute'` for documents that change once a month | Use a day. Less refresh, less cost |
| Forgetting that the service costs money while idle | `SUSPEND` it during a break |
| Thinking row-level security filters the results | It does not. Anyone who can use the service can find everything in it. Lesson 21 proves it |

## Quiz

1. Why is hybrid search a good default for a support help centre?
2. Your documents change every Friday. Which `TARGET_LAG` makes sense?

<details><summary>Answers</summary>

1. Customers use their own words (vector) and also type exact error codes (keyword).
2. A long one, such as 1 day, plus a manual `REFRESH` after the Friday update.
</details>

**Next:** [Lesson 9: Build the RAG chain](09-rag-chain.md)
