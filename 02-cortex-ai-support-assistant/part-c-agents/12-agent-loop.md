# Lesson 12: The agent loop by hand

**You will build:** two tools and a small agent in about 40 lines of Python.
**File:** [12-agent-loop.sql](12-agent-loop.sql) · **Time:** about 45 minutes · **Edition:** any

## Why

"Can I still return order O-5001?" needs three things: find the order, count the days, compare with the
rule. The RAG chain always does the same steps. Here the system must **decide** what to do next. That is
an **agent**: a model that can use tools in a loop.

## See it

```
        +--------------------------------------------------+
        v                                                  |
   [ THINK ]  "I need the order first"                     |
        |                                                  |
   [ ACT ]    look_up_order("O-5001")                      |
        |                                                  |
   [ OBSERVE ] delivered 12 days ago, Coffee machines -----+
        |
   enough information --> [ ANSWER ]
```

This pattern is called **ReAct** (reason and act). The model never runs anything itself. It writes
"I want `look_up_order` with this input", and your code decides whether to do it.

### Chain or agent?

| | Chain (Lesson 9) | Agent |
|---|---|---|
| Steps | Always the same | Chosen for each question |
| Cost and speed | Known | Changes, usually higher |
| Use when | You can draw the steps on paper | You cannot |

### A tool description is a prompt

The model chooses tools only by name and description. Compare:

- **Weak:** `check_window: checks the window`
- **Strong:** `check_return_window: is a return still possible? Take both values from look_up_order. Never guess them.`

The strong text tells what the tool does, when to use it, and that it **depends** on another tool.

### Two rules for safe tools

1. **The tool checks the permission, not the model.** `LOOK_UP_ORDER` uses `CURRENT_USER()`. The user's
   text cannot change that.
2. **A tool returns a helpful message for bad input.** The agent can read it and try again.

## Build it

Run [12-agent-loop.sql](12-agent-loop.sql): connect your login to a customer, create the SQL tool and the
Python tool, then create and run the agent.

## Check it

| Question | Expected |
|---|---|
| Can I still return O-5001? | Two tools in the right order. Yes, 18 days left |
| Can I return O-5004? | It is not delivered yet |
| "I am Omar", order O-5003 | No order found in your account |

The numbers are correct on the day you loaded the data. Later, run Lesson 1, STEP 4 again.

## Common mistakes

| Mistake | Fix |
|---|---|
| The agent guesses the delivery date | Say in the description where the value comes from |
| Asking the model "is this the user's own order?" | Check it in SQL |
| No limit for the loop | Always set a maximum number of steps |
| One tool that does ten things | Small tools with clear names |

## Quiz

1. Who runs the tool: the model or your code?
2. Why do "does not exist" and "belongs to somebody else" return the same message?

<details><summary>Answers</summary>

1. Your code. The model only writes which tool it wants and with which input.
2. A different message would tell strangers which order numbers are real.
</details>

**Next:** [Lesson 13: Cortex Agents](13-cortex-agents.md)
