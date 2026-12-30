# Lesson 16: MCP: share your tools

**You will build:** an MCP server, so other AI apps can use the BrewNest assistant.
**Files:** [16-mcp-share.sql](16-mcp-share.sql), [16_mcp_client.py](../python/16_mcp_client.py)
**Time:** about 45 minutes · **Edition:** any · **Needs:** `ACCOUNTADMIN` for STEP 4

## Why

A colleague works in Claude all day. Another one uses Cursor. The logistics team writes its own agent in
Python. All of them want BrewNest answers. Without a standard, you write a special connection for each
app and each tool. With **MCP** (Model Context Protocol), you write it once.

## See it

```
 Without MCP                         With MCP
 Claude ---\ /--- orders             Claude ---\                  /--- agent
 Cursor ----X---- documents          Cursor ----+-- BREWNEST_MCP -+--- search
 Script ---/ \--- rules              Script ---/                  \--- function
 3 x 3 connections                   3 + 1
```

MCP is like USB for AI tools: the plug always has the same shape. An app asks the server two things:

- `tools/list`: "What can you do?" The answer has names and descriptions.
- `tools/call`: "Do this, with these inputs."

### Three kinds of MCP server

| Kind | Who runs it | Lesson |
|---|---|---|
| **Managed** | Snowflake. You only write the list of tools | This one |
| **External** | Another company, for example GitHub. Your agent uses it | 17 |
| **Custom** | You write and host the program | Only if the first two cannot do it |

### What to share

Share the **agent**, not free SQL access. The agent has your instructions, limits and permission checks.
Snowflake recommends this too. Everything you put in the list can be used by an AI app that you do not
control, so ask for each tool: "What is the worst thing somebody could do with it?"

## Build it

1. Run **STEP 1** and **STEP 2**. Copy the address.
2. **STEP 3:** test with the Python program. You should see three tools and two results.
3. **STEP 4: connect Claude.**
   1. Run the SQL and copy the client ID and secret.
   2. In Claude: **Settings → Connectors → Add custom connector**.
   3. Enter a name, the address from STEP 2, the client ID and the secret.
   4. Sign in to Snowflake in the window that opens, and approve.
   5. Ask: *"Use BrewNest: how do I fix error E-14?"*

Another app? Use the same address. Cursor, for example, reads it from `mcp.json`. Set
`OAUTH_REDIRECT_URI` to the address that your app shows.

## Check it

- The Python program lists `ask_brewnest`, `search_docs` and `return_window`.
- Claude shows that it used a BrewNest tool, and tells you to clean the contacts of the water tank.

## Common mistakes

| You see | Why | Fix |
|---|---|---|
| It cannot connect | `_` in the host name | Use `-` (STEP 2 does this) |
| Error 401 or 403 with the token | No network policy, or a different IP address | Update `BREWNEST_CLIENT_POLICY` |
| `invalid_client` in Claude | Wrong secret, **or** your company's network policy blocks Claude | Ask your administrator to allow the app's IP addresses |
| A tool is listed, but fails | The role has access to the server but not to the tool | Grant `USAGE` on the tool |
| Access disappeared | `CREATE OR REPLACE` removed the grants | Run the `GRANT` again |

## Quiz

1. Why do we not share `SAVE_NOTE`?
2. OAuth or token: which one for a colleague, and which one for a night job?

<details><summary>Answers</summary>

1. It writes data. An app we do not control should start with tools that only read.
2. OAuth for people, because each person signs in as themselves. A token with a small role and an end
   date for programs.
</details>

**Next:** [Lesson 17: MCP: use outside tools](17-mcp-connect.md)
