# Lesson 7: Embeddings and vector search

**You will build:** a small search engine that finds text by meaning.
**File:** [07-embeddings.sql](07-embeddings.sql) · **Time:** about 30 minutes · **Edition:** any

## Why

The customer writes "water comes out slowly". The help page says "low pump pressure". No word is the
same, so a normal text search finds nothing. We need to search by **meaning**.

## See it

An **embedding model** turns text into a long list of numbers, called a **vector**. Texts with a similar
meaning get vectors that are close together, like cities on a map.

```
        ^
        |   * "send it back"
        |  * "return a product"
        |
        |                          * "low pump pressure"
        |                        * "water comes out slowly"
        +------------------------------------------------>
```

### Measure the distance

| Measure | Idea | Better when |
|---|---|---|
| **Cosine similarity** | Do both arrows point the same way? | Higher. The usual choice for text |
| **L2 (Euclidean)** | A straight line between two points | Lower |
| **L1 (Manhattan)** | Walking along the streets | Lower |

### Exact and approximate search

- **KNN** (*k* nearest neighbours) compares the question with **every** vector. Exact, and fine for a few
  thousand chunks. This is what we build by hand.
- **ANN** (approximate nearest neighbours) uses an index and checks only a small part. It may miss a
  result now and then, but it is fast with millions of vectors.
- **HNSW** is a popular ANN index. Think of a road map: motorways first, then main roads, then small
  streets. **LSH** (put similar items in the same bucket) and **FAISS** (a library with several indexes)
  are other names you will meet. In Snowflake you do not choose or build an index; Cortex Search does it.

### Choose an embedding model

| Question | Why it matters |
|---|---|
| Which languages? | An English model is weak in German |
| How long are your chunks? | Text over the model's limit is cut off |
| How many numbers per vector? | More can be more exact, but costs more storage |
| Does it do well on **your** questions? | Test it (Lesson 10) |

We use `snowflake-arctic-embed-l-v2.0`: many languages, 1,024 numbers. If you change the model later, you
must embed **every** chunk again. Vectors from two models cannot be compared.

## Build it

Run [07-embeddings.sql](07-embeddings.sql): look at one embedding, compare three sentences, embed all
chunks, search by hand, then find the weak point.

## Check it

- STEP 2: the sentence about returning a product has the highest score.
- STEP 4: the E-27 section is near the top.
- STEP 5: you see that an exact code is a job for keyword search.

## Common mistakes

| Mistake | Result |
|---|---|
| Different models for chunks and questions | Random results, or an error about dimensions |
| "A score of 0.6 is bad" | Scores have no fixed meaning. Compare them only with each other |
| Embedding full documents | One vector for ten topics is close to nothing |

## Quiz

1. When is KNN good enough?
2. A customer types only "E-40". Which search is safer: vector or keyword?

<details><summary>Answers</summary>

1. With a small number of vectors (a few thousand), or when you need an exact result.
2. Keyword. The code has no meaning to compare, but it is written exactly in the text.
</details>

**Next:** [Lesson 8: Cortex Search](08-cortex-search.md)
