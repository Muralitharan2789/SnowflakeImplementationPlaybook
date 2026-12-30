# Lesson 15: A multi-agent system

**You will build:** a front desk agent that sends each question to one of three specialists.
**File:** [15-multi-agent.sql](15-multi-agent.sql) · **Time:** about 60 minutes · **Edition:** any

## Why

BrewNest grows. The orders team, the support team and the warranty team each want to change "their" part
of the assistant without breaking the others. One large agent with everybody's instructions becomes
difficult to change. So we do what a company does: a **front desk** and **specialists**.

## See it

```
                              +--> ORDERS_AGENT    order, return, refund ---+
 customer --> BREWNEST_ROUTER-+--> SUPPORT_AGENT   errors, cleaning         +--> uses ORDER_TOOLKIT
              supervisor      +--> WARRANTY_AGENT  is the repair free? -----+    (shared tools)
```

This is the **supervisor pattern**. The supervisor does not solve the problem. It understands the
question, chooses a specialist, and gives the answer back.

### What each agent can see

| | Sees | Does not see |
|---|---|---|
| Router | The conversation, and the name and description of each specialist | Their tools and instructions |
| Specialist | One complete question from the router, and its own tools | The conversation |

So two texts decide the quality: the **description** of each specialist, and the router's instruction to
write a **complete question** for it.

### Router or toolset?

| `agent_router` | `agent_toolset` |
|---|---|
| Asks another agent to do the job | Borrows another agent's tools |
| The specialist thinks and answers | You think, with more tools |
| Extra model calls | No extra agent |

### Do you need several agents at all?

Start with **one** agent. Move to a router when different teams own the parts, when users need different
permissions, or when one agent has too many tools. Every handover costs time and credits and can go
wrong. Limits to know: routing goes **one level** deep, and a specialist cannot route again.

> **If you know Databricks:** this is the job of a *supervisor agent*.

## Build it

Run [15-multi-agent.sql](15-multi-agent.sql). Do not skip STEP 4: test each specialist alone before you
create the router.

## Check it

| Question | Specialist |
|---|---|
| Where is O-5004? | Orders |
| E-14 | Support |
| Would a repair of O-5002 be free? | Warranty |
| Capital of France | None |

Then run the **hard question** three times. It needs Orders **and** Warranty. Snowflake's own guidance
says that answers which need data from two agents are less reliable. If your results change, use this
rule: *keep data that is used together in the same agent*. A good repair is to give `ORDERS_AGENT` the
`check_warranty` tool as well.

## Common mistakes

| You see | Why | Fix |
|---|---|---|
| Error `399518` | The key under `tool_resources` is not the router tool's name | Make both the same |
| Warning `399569` | The caller may not use one specialist | Grant `USAGE` on that agent |
| "Which order do you mean?" | The router sent an incomplete question | Improve the router's instructions |
| The permission test always passes | Your secondary roles are active | `USE SECONDARY ROLES NONE` |

## Quiz

1. Why does a specialist not understand "Can I return it?"
2. When is one agent better than four?

<details><summary>Answers</summary>

1. It does not see the conversation. The router must write "Can order O-5002 be returned?".
2. When one team owns everything and there are few tools. It is faster, cheaper, and cannot send a
   question to the wrong place.
</details>

**Next:** [Lesson 16: MCP: share your tools](16-mcp-share.md)
