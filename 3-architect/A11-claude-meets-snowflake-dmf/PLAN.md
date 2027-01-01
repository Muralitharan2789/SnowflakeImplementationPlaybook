# A11 (was Lesson 02): Claude Meets Snowflake DMF (AI Takes Action)

Source: https://cloudyard.in/2026/11/claude-meets-snowflake-dmf-ai-takes-action/ (Sachin Mittal, 13 Nov 2026)
Builds on: Lesson 01, now `2-practitioner/P08-metadata-driven-data-quality` (needs its DMF_DB objects to exist, so do NOT run 01's cleanup first).

## Core idea
Claude is the chat front end. Business logic stays in Snowflake.

```
Claude (custom remote MCP connector)
   -> Snowflake managed MCP Server (OAuth)
      -> Cortex Agent (picks the tool)
           |-- READ    : Cortex Analyst -> Semantic View -> latest-result view
           `-- EXECUTE : stored procedure wrapper -> lesson 01's RUN_DMFS_MANUALLY()
```
Two abilities: ask "what is the DQ status?" (read-only) and say "run the checks" (action, reports real outcome).

## Prerequisites
- [ ] Lesson 01 objects exist in DMF_DB (metadata, audit, alerts tables and both procedures)
- [ ] Account has Cortex Agents, Cortex Analyst, Semantic Views and managed MCP servers (check region/edition)
- [ ] You can use ACCOUNTADMIN (or equivalent) for the OAuth integration and role setup
- [ ] A Claude plan that supports custom remote MCP connectors
- [ ] A small warehouse (the script creates DQ_WH)

## Steps (matches 01_setup.sql)
1. [ ] Latest-result view `VW_DQ_LATEST` (one row per rule: PASS / ISSUE / NOT_RUN)
2. [ ] Semantic view `SV_DATA_QUALITY` (business meaning for Cortex Analyst)
3. [ ] Wrapper procedure `SP_EXECUTE_DQ_RUN` (returns JSON status)
4. [ ] Role + grants
5. [ ] Cortex Agent `DQ_OPERATIONS_AGENT`
6. [ ] MCP server `DQ_MCP_SERVER`
7. [ ] OAuth security integration
8. [ ] Connect Claude (manual, in claude.ai connector settings)
9. [ ] Test read, then test execute
10. [ ] Clean up with `99_cleanup.sql`

## IMPORTANT: syntax is unverified
The article's full code wasn't available to me. Semantic view, agent spec, MCP server spec and OAuth syntax in the
SQL are my best reconstruction. These are new Snowflake features and syntax changes between releases.
When a statement errors, check it against the article and current Snowflake docs. Don't assume the script is wrong
or right until you do.

## Things to watch
- **An AI can now trigger a procedure.** Keep the role least-privilege (never ACCOUNTADMIN) and keep the agent's confirm-before-run instruction.
- **Cost:** Cortex Analyst, agents and the warehouse all use credits. Keep it small and clean up promptly.
- **Secrets:** the OAuth client secret grants access. Don't paste it in chats, files or git.
- **The article's own gotcha:** the first execute test failed because the role lacked procedure and table privileges (procedures run EXECUTE AS CALLER). Expect to hit privilege errors and fix grants.

## Notes
(write what you learn here)
