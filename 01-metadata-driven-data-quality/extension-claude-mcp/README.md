# Extension: ask Claude about data quality

**You will build:** a way to ask "which critical rules are failing?" in Claude, and to start the checks from there.
**Files:** [01_setup.sql](01_setup.sql), [99_cleanup.sql](99_cleanup.sql)

> **Status: not yet run in Snowflake.** The syntax follows the tested lessons
> [11](../../02-cortex-ai-support-assistant/part-c-agents/11-ask-data.md),
> [14](../../02-cortex-ai-support-assistant/part-c-agents/14-full-agent.md) and
> [16](../../02-cortex-ai-support-assistant/part-c-agents/16-mcp-share.md) of the Cortex course. If a statement
> fails, compare it with the current Snowflake documentation.

## Before you start

- Finish the [data quality lesson](../README.md) to at least ACT 7, and **do not clean it up yet**.
- New to agents or MCP? Do lessons 11, 13 and 16 of the
  [Cortex course](../../02-cortex-ai-support-assistant/README.md) first. This extension does not explain the basics again.
- You need `USERADMIN` (the role), `ACCOUNTADMIN` (Cortex access and OAuth) and `SYSADMIN` (owner of everything else), and a Claude plan that allows custom connectors.

## See it

```
Claude --(OAuth)--> MCP server --> Cortex Agent --+--> READ: semantic view --> VW_DQ_LATEST
                                                  +--> ACT:  SP_EXECUTE_DQ_RUN --> RUN_DQ_CHECKS
```

Claude is only the chat window. The rules, the checks and the permissions stay in Snowflake.

## Build it

1. The script assumes the main lesson ran as `SYSADMIN` (its ACT 0). If you used another role, put its name on the lines marked `OWNER ROLE`.
2. Run **STEP 1 to STEP 4**. Stop if the test as the small role fails: an agent cannot fix a missing grant.
3. Run **STEP 5**, and compare the agent's answer with the SQL query below it.
4. Run **STEP 6** and **STEP 7**. Copy the address, the client ID and the secret.
5. **Connect Claude:** Settings → Connectors → Add custom connector. Enter the address, client ID and secret, then
   sign in to Snowflake and approve.

## Check it

| Ask Claude | Expect | Verify in Snowflake |
|---|---|---|
| "What is the data quality status per table?" | The same numbers as the scorecard | `SELECT * FROM DMF_DEMO_DB.DQ.VW_DQ_SCORECARD;` |
| "Run the data quality checks." | It asks you to confirm, then reports the summary | A new `CLAUDE` row in `DMF_DEMO_DB.DQ.DQ_RUN_LOG` |

## Design choices

| Choice | Why |
|---|---|
| Claude can reach one agent and no free SQL | A smaller door is easier to guard |
| The procedure runs with its owner's rights | Claude's role needs no write access to any table |
| Issues found is a successful run; errors are not | "The checks found bad data" and "the checks did not run" need different actions |
| The semantic view has no sum of measured values | The values mix rows, percentages and seconds |

## Common mistakes

| You see | Fix |
|---|---|
| The tool is listed but fails | Grant on the agent, semantic view and procedure too, not only on the MCP server |
| Access disappeared | `CREATE OR REPLACE` removed the grants. Run the `GRANT` lines again |
| `invalid_client` in Claude | Wrong secret, or a network policy blocks Claude |
| Sign-in uses the wrong role | Set your default role as shown in STEP 7, and set it back afterwards |

## Cleanup

Run [99_cleanup.sql](99_cleanup.sql) here first, then the one in the main lesson.

Idea from [Claude Meets Snowflake DMF](https://cloudyard.in/2026/11/claude-meets-snowflake-dmf-ai-takes-action/) by Sachin Mittal.
