# Lesson 24: Monitor and control cost

**You will build:** a daily view of usage, speed, quality and cost, with a budget and an alert.
**File:** [24-monitor.sql](24-monitor.sql) · **Time:** about 40 minutes
**Edition:** any · **Needs:** `ACCOUNTADMIN` for cost

## Why

A normal program breaks loudly. An assistant breaks quietly: it still answers, only worse. And a cheap
question becomes expensive when ten thousand people ask it. You must look before somebody complains.

## See it

| Question | Measure | Warning sign |
|---|---|---|
| **Used?** | Questions per day | Suddenly fewer: people have stopped trusting it |
| **Fast?** | Median and P95 time | P95 goes up, the median does not |
| **Healthy?** | Errors by type | New error after a release |
| **Good?** | A judge on a small random sample, thumbs down | Many "not answered" for one topic |
| **Cost?** | Credits per request | Goes up without more users: longer prompts or more steps |

### Test before, watch after

| Offline evaluation (Lesson 22) | Online monitoring (this lesson) |
|---|---|
| Fixed questions, before the release | Real questions, after the release |
| You know the right answer | You do not know it |
| "May we release?" | "Is it still good?" |

The two belong together: a bad answer today becomes a test question tomorrow.

### Four ways to limit cost

1. **Agent budget** (Lesson 13): one question cannot run forever.
2. **Resource monitor** (Lesson 1): stops the warehouse. It does not see AI credits.
3. **Budget** (this lesson): adds up and warns. It does not stop by itself, but it can start a procedure
   that removes the permission.
4. **Per-user quota**: a limit for each person. Useful when many people use AI in your account. See
   "Per-user quotas" in the Snowflake documentation.

> **If you know Databricks:** this is the job of *Lakehouse Monitoring* and the *inference tables*. *AI
> Gateway* adds request logging, usage tracking and limits to a serving endpoint. Here there is no
> separate gateway to switch on: every agent request is already recorded (`GET_AI_OBSERVABILITY_EVENTS`,
> STEP 1), usage is in `ACCOUNT_USAGE` (STEP 4), and limits come from budgets and quotas.

## Build it

Run [24-monitor.sql](24-monitor.sql). Ask the agents a few questions first, so there is something to see.

## Check it

- STEP 2 shows your questions with a median and a P95 time.
- STEP 4 shows which AI function cost the most. New data can take some hours to appear.
- The alert ran once, and `COST_ALERTS` is empty.

## Common mistakes

| Mistake | Fix |
|---|---|
| Judging every live answer | It can cost more than the agent. Take a sample |
| Keeping questions forever | They can contain private data. Decide how long you keep them |
| Only looking at the average | Look at P95, and at single bad answers |

## Quiz

1. The number of users is the same, but the cost doubled. Name two possible reasons.
2. Does a budget stop the agent at 100%?

<details><summary>Answers</summary>

1. For example: longer instructions, more chunks, more steps per question, a bigger model.
2. No. It warns. To stop, connect an action that removes the permission.
</details>

**Next:** [Lesson 25: Final project](25-final-project.md)
