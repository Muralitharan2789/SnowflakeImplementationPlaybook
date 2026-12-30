# Lesson 6: Clean and chunk

**You will build:** small, clean pieces of text ("chunks") that a search can find.
**File:** [06-clean-and-chunk.sql](06-clean-and-chunk.sql) · **Time:** about 35 minutes · **Edition:** any

## Why

A customer asks about error E-27. The help page explains four error codes. If you send the full page,
you pay for four answers and the model must find the right one. If you cut it badly, "Run a full
descaling cycle" ends up in a piece that no longer says *E-27*. Good chunks solve both problems.

## See it

```
 Too big                    Too small                   About right
 +--------------------+     +--------------------+      +------------------------+
 | E-14 ... E-27 ...  |     | "Run a full        |      | E-27: Low pump pressure|
 | E-31 ... E-40 ...  |     |  descaling cycle." |      | ...usual cause is      |
 +--------------------+     +--------------------+      | limescale. Run a full  |
 costly, less precise       no idea which error         | descaling cycle.       |
                                                        +------------------------+
```

| Word | Meaning | Start with |
|---|---|---|
| **Chunk size** | How long one piece is | 1,000 to 1,500 characters |
| **Overlap** | Text repeated from the end of the last piece, so a sentence is not lost | About 10% of the size |

### Ways to cut

| Method | Idea | Use it for |
|---|---|---|
| Fixed or recursive size | Cut every *N* characters, at a paragraph if possible | Text without headings |
| **By heading** | One section, one chunk | Policies, guides (**we use this**) |
| Semantic | Cut where the topic changes, found with embeddings | Long talks, transcripts |
| Windowed | Find a small chunk, also send its neighbours | Step-by-step guides |
| Parent document | Find a small chunk, send the full document | Short documents, legal text |

Snowflake has functions for the first two. Windowed and parent document are a few lines of SQL (STEP 6).
There is no ready function for semantic chunking. You can build it by comparing the embeddings of
neighbouring sentences (Lesson 7), but try headings first.

## Build it

Run [06-clean-and-chunk.sql](06-clean-and-chunk.sql):

1. **Clean**: remove the menus, cookie banners and page headers. Read the result.
2. **Cut by size**, then **cut by heading**.
3. **Compare** the two: which one keeps the returns table complete?
4. **Save** the winner to `DOC_CHUNKS`, with its heading, source and ID.
5. Try the **windowed** and **parent document** ideas.
6. Use `AI_EXTRACT` to get fixed fields from the scanned card.

## Check it

- "By heading" has at least one chunk with the complete returns table.
- `AI_EXTRACT` returns 24, 12 and 6 months.
- No chunk contains "We use cookies".

## Common mistakes

| Mistake | Result | Fix |
|---|---|---|
| Cleaning without reading the result | A rule disappears without a warning | Always look at `CLEAN_DOCS` |
| Chunks without a source | You cannot show where an answer came from | Keep file name and ID |
| Choosing a size because a blog said so | Weak answers | Measure it (Lesson 10) |

## Quiz

1. Why do we put the heading inside the chunk text?
2. A rule and its exception are in two different chunks. Name one method that helps.

<details><summary>Answers</summary>

1. The search reads the text. Without "E-27" in the text, a question about E-27 may not find it.
2. Windowed (send the neighbours), parent document (send everything), or a larger overlap.
</details>

**Next:** [Lesson 7: Embeddings and vector search](07-embeddings.md)
