# Lesson 14: The full agent

**You will build:** one assistant with documents, data, memory, and a record of each step.
**File:** [14-full-agent.sql](14-full-agent.sql) · **Time:** about 45 minutes · **Edition:** any

## Why

"Can O-5001 be returned, and what does it cost if the box is open?" The order is in a table. The days
need a calculation. The fee is in a PDF. Until now, no single part could answer this. The full agent can.

## See it

```
                         +--> search_help_docs      "What does the policy say?"
                         +--> shop_analytics        "How many? Which is the best?"
 question --> AGENT -----+--> look_up_order         "What is order O-5001?"
                         +--> check_return_window   "Is it too late?"
                         +--> save_note, read_notes "Remember that I..."
```

### Two kinds of memory

| | Short-term | Long-term |
|---|---|---|
| Remembers | This conversation | Facts for next week |
| In Snowflake | A **thread** | Your own table, with two small tools |
| Example | "Can *it* still be returned?" | "I prefer bullet points" |

Cortex Agents have no built-in memory across threads, so we add a small table. Be careful with it: store
only what the user asked you to store, and let each user see only their own notes.

### Traces and spans

A **trace** is the full story of one question. A **span** is one step in it.

```
 trace: "Can O-5001 be returned...?"                       6.1 s
   |-- span: planning                                      1.4 s
   |-- span: tool look_up_order                            0.6 s
   |-- span: tool check_return_window                      0.5 s
   |-- span: tool search_help_docs                         0.8 s
   |-- span: write the answer                              2.8 s
```

(The times are an example.) When an answer is wrong or slow, open the trace first. It shows whether the
agent chose the wrong tool, the tool returned bad data, or the model misread good data.

## Build it

Run [14-full-agent.sql](14-full-agent.sql) step by step. STEP 1 changes your access from *customer* to
*staff*. This is important: `shop_analytics` can read all orders, so this agent must never be given to
customers.

## Check it

| Question | Tools you should see |
|---|---|
| What does E-31 mean? | `search_help_docs` |
| Which product brings the most revenue? | `shop_analytics` |
| Please remember that... | `save_note` |
| O-5001 and an open box | Order, window and documents |

In STEP 5 the agent understands "it", although the second question does not name the order.

## Common mistakes

| Mistake | Fix |
|---|---|
| Two tools with similar descriptions | Write what each one is **not** for ("Not for totals") |
| Follow-up questions fail | Send `thread_id` and the ID of the last **assistant** message |
| Saving everything as a "memory" | Save only on request, and never private data |

## Quiz

1. A user returns after a month and expects the agent to know their name. Does a thread help?
2. The answer has the wrong delivery date. The trace shows that the tool returned the right one. Where is
   the mistake?

<details><summary>Answers</summary>

1. Only if the app continues the same thread. A new thread knows nothing. This needs long-term memory.
2. In the model's last step. The tool is fine. Improve the response instructions or use a stronger model.
</details>

**Next:** [Lesson 15: A multi-agent system](15-multi-agent.md)
