# Lesson 18: Version and release

**You will build:** a safe way to change the assistant, with a way back.
**Files:** [18-version-and-release.sql](18-version-and-release.sql), [agent_spec.yaml](../deploy/agent_spec.yaml),
[release.py](../deploy/release.py) · **Time:** about 40 minutes · **Edition:** any

## Why

On Friday afternoon somebody changes one sentence in the instructions. On Saturday the assistant promises
free returns to everyone. Who changed it? What was the old text? How do you go back in one minute? Versions
answer all three questions.

## See it

```
 VERSION$1  "three sentences"   <--- PRODUCTION   (what the app uses)
 VERSION$2  copy of your draft  (COMMIT turns the LIVE draft into a fixed version)
 VERSION$3  "two sentences"     <--- you test this one by its number (from agent_spec.yaml)

 Release  = move the name PRODUCTION to VERSION$3
 Rollback = move it back to VERSION$1
```

A named version can never be changed. That is why you can trust it.

### What belongs in a release?

An assistant is more than a prompt. Keep these together in Git: agent spec, tool code, semantic view,
search service definition, tests.

### Dev, test and prod

| Place | Used by | Data |
|---|---|---|
| Dev | You | Invented |
| Test | You and the testers | Close to real, without private data |
| Prod | Customers | Real |

The usual way is one database per place, filled by the **same files**. There are two ideas:

- **Deploy the code:** run the same scripts in each place. We do this, and `release.py --database` helps.
- **Deploy the model:** build something once in dev and copy the finished object. This makes sense for
  models you train yourself, because training again costs money and gives a different result.

### What can change, and what must you test?

| What changed | What to test again | How it reaches prod |
|---|---|---|
| Agent instructions or model | The evaluation (Lesson 22) and the smoke tests | New agent version, move `PRODUCTION` |
| A tool (SQL or Python function) | The code checks of Lesson 22, STEP 1, then the agent | The same scripts in each database. Not part of the agent version! |
| The documents (knowledge base) | The search tests of Lesson 10 | Load and chunk the new files. The search service refreshes itself (`TARGET_LAG`) |
| A prompt in your own procedure | The table in STEP 5, then the evaluation | A new row, then make it active |

Test only what changed, but always run the cheap smoke tests. A new document is **not** a new agent
version: `PRODUCTION` stays the same, and the answers change anyway. So run the search tests after
every load.

**Tools for the scripts:** `deploy/github_actions_example.yml` runs `release.py` after a change in Git.
The Snowflake CLI (`snow sql -f ...`) runs the same SQL files in each place. For many objects, **DCM
Projects** describe the wanted state in files and show a plan before they change anything, like
*Declarative Automation Bundles* on Databricks.

> **If you know Databricks:** there, models and agents are packaged with MLflow and registered in Unity
> Catalog (earlier, in the Workspace registry). In Snowflake the agent is a database object that already
> has versions, so there is no packaging step. Models that you train yourself go in the Snowflake Model
> Registry. For the *prompt registry*, use agent versions, Git, and the small table in STEP 5.

## Build it

Run [18-version-and-release.sql](18-version-and-release.sql). You change one sentence in the file, create a
version, compare old and new, release, and go back. Then try the program in STEP 6.

## Check it

- `SHOW VERSIONS` shows three versions, and `PRODUCTION` is on `VERSION$3`.
- After the rollback, `!PRODUCTION` gives the longer answer again.

## Common mistakes

| Mistake | Fix |
|---|---|
| The app asks for the agent without a version | Ask for `BREWNEST_ASSISTANT!PRODUCTION` |
| `Version not found` (399535) with `!production` | The name is stored in capitals. Write `!PRODUCTION` |
| `There is already a live version. Please commit it first.` | `ADD VERSION FROM` needs an agent without a LIVE draft. Run `ALTER AGENT ... COMMIT` first |
| `CREATE OR REPLACE AGENT` in production | It deletes all versions. Use `ADD VERSION` |
| `agent_spec.yaml not found in source stage` | Wrong folder or file name in the stage |
| `MODIFY VERSION LAST SET ALIAS ...` is a syntax error | `MODIFY VERSION` needs the system name, for example `VERSION$3` |

## Quiz

1. Why does the app use the name `PRODUCTION` and not `VERSION$3`?
2. You changed the text of `LOOK_UP_ORDER`. Does an agent rollback also bring back the old function?

<details><summary>Answers</summary>

1. You can release or go back without changing the app.
2. No. The version keeps the agent's spec, not the code of its tools. Keep functions in Git too.
</details>

**Next:** [Lesson 19: Give it to users](19-give-it-to-users.md)
