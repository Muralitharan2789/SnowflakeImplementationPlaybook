# Lesson 13: Cortex Agents

**You will build:** the agent from Lesson 12 again, this time managed by Snowflake.
**File:** [13-cortex-agents.sql](13-cortex-agents.sql) · **Time:** about 35 minutes · **Edition:** any

## Why

Your 40-line agent works. For a real shop you also need chat history, a record of each run, permissions,
versions, and somebody to repair the loop at night. **Cortex Agents** gives you these things. You
describe the agent, and Snowflake runs it.

## See it

| Your code in Lesson 12 | In a Cortex Agent |
|---|---|
| `RULES` | `instructions` |
| `TOOLS` | `tools` and `tool_resources` |
| `MAX_STEPS` | `budget` |
| The `for` loop | Snowflake |
| `steps` | The response, and traces (Lesson 14) |

### Managed or custom?

| | Cortex Agent | Your own agent code |
|---|---|---|
| Start | Minutes | Days |
| Control of each step | Less | Full |
| Permissions, traces, versions | Included | You build them |
| Choose it when | Tools and instructions are enough | You need a fixed or unusual process |

**LangGraph** is the best-known library for custom agents. You draw the process as a graph: boxes are
steps, arrows are decisions, and you can stop for a human approval. You can run such an agent in a
container in Snowflake or on your own server, and it can still use Snowflake's models, search and tools
(Lessons 9 and 16 show the connections). This course does not include a LangGraph lab.

> **If you know Databricks:** *Agent Bricks* builds common agents from a form. In Snowflake you build
> the same things from parts you already know, in SQL or in **AI & ML → Agents**:
>
> | Agent Bricks | In this course |
> |---|---|
> | Knowledge Assistant | An agent with one Cortex Search tool (Lessons 8 and 13) |
> | Supervisor Agent | The router agent with sub-agents (Lesson 15) |
> | Information Extraction | `AI_EXTRACT` (Lesson 6) or `AI_COMPLETE` with a JSON format (Lesson 3) |
>
> The *ResponsesAgent* interface of the Mosaic AI Agent Framework has no partner either: a Cortex Agent is
> called with a list of messages and returns content, the same for SQL, REST and MCP.

## Build it

1. Run **STEP 1** and read the YAML from top to bottom.
2. Run **STEP 2** and open the JSON response.
3. Run **STEP 3**. It creates `ASK_AGENT`, a helper that we use from now on.
4. You can also talk to the agent in Snowsight: **AI & ML → Agents → BREWNEST_ASSISTANT**.

## Check it

- O-5001: two tools in the correct order, then a yes.
- O-5003: not found, because it is not your order.
- E-27: the agent does not know yet.

## Common mistakes

| You see | Why | Fix |
|---|---|---|
| An error about the specification | Wrong spaces in the YAML | Use two spaces per level, never tabs |
| "tool resource not found" | The key in `tool_resources` is not the tool name | Make both exactly the same |
| The agent ignores a tool | The description is too vague | Write **when** to use it |
| It works for you but not for a colleague | An agent uses the caller's permissions | Grant the agent **and** each tool (Lesson 19) |

## Quiz

1. Where do you write "always look up the order first"?
2. Your process must wait for a manager's signature between two steps. Managed or custom?

<details><summary>Answers</summary>

1. In `instructions.orchestration`. The style of the answer goes in `instructions.response`.
2. Custom, for example with LangGraph, because you need exact control of the steps.
</details>

**Next:** [Lesson 14: The full agent](14-full-agent.md)
