# Lesson 4: Use AI on table rows

**You will build:** a daily job that labels, scores and summarises every new support ticket.
**File:** [04-ai-on-rows.sql](04-ai-on-rows.sql) · **Time:** about 30 minutes · **Edition:** any

## Why

BrewNest's support lead reads every ticket on Monday morning to find the urgent ones. That is a language
task repeated many times, so it is a perfect job for AI. Nobody needs to chat with it. The result just
has to be ready when people arrive.

## See it

| | Real-time | Batch |
|---|---|---|
| Example | A customer waits for an answer | Label last night's tickets |
| Runs | One request at a time | Many rows together, on a schedule |
| Matters most | Speed | Cost, and not missing a row |
| In Snowflake | Agent, REST API, app (Parts C and D) | AI functions inside SQL, started by a **task** |

```
 TICKETS ---- only new rows ----> [ TASK, daily at 06:00 UTC ] ----> TICKET_INSIGHTS
                                    AI_CLASSIFY   topic                    |
                                    AI_SENTIMENT  feeling                  v
                                    AI_COMPLETE   short summary      normal reports
```

### Choose the special function first

| Need | Function |
|---|---|
| Choose from fixed labels | `AI_CLASSIFY` |
| Yes or no, for example in `WHERE` | `AI_FILTER` |
| Positive or negative | `AI_SENTIMENT` |
| One summary of many rows | `AI_AGG` |
| Pull out fields | `AI_EXTRACT` (Lesson 6) |
| Anything else | `AI_COMPLETE` with your own prompt |

The special functions need less prompt writing and give a more predictable result.

## Build it

Run [04-ai-on-rows.sql](04-ai-on-rows.sql):

1. **Classify** five tickets.
2. **Filter** for safety problems, and **summarise** all tickets into three lines.
3. Create the **task**. It reads only tickets that are not in `TICKET_INSIGHTS` yet.
4. Run it once with `EXECUTE TASK`, then check the results.

## Check it

- STEP 2 finds ticket **T-08** (burning smell).
- After the first run, `TICKET_INSIGHTS` has **12** rows.
- After you add T-13 and run again, there are **13** rows, and only one is new.

## Common mistakes

| Mistake | What happens | Fix |
|---|---|---|
| Running AI on the whole table each night | You pay again for old rows | Process only new rows, as in STEP 3 |
| Labels that overlap | Results change between runs | Add a `description` to each label |
| Using AI for a simple check | Slow and costly | `WHERE BODY ILIKE '%E-27%'` is free and exact |
| "My task did nothing" | New tasks are suspended | `EXECUTE TASK` for one run, `RESUME` for the schedule |

## Quiz

1. Why does the task use `NOT EXISTS`?
2. A manager wants the number of tickets that mention "E-27". Which AI function do you use?

<details><summary>Answers</summary>

1. So each ticket is sent to the model only once. It saves money and avoids duplicate rows.
2. None. A text search in SQL is exact, faster and cheaper.
</details>

**Next:** [Lesson 5: Choose and read documents](../part-b-rag/05-read-documents.md)
