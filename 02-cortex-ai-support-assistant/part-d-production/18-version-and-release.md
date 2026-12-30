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
 VERSION$1  "three sentences"   <--- production   (what the app uses)
 VERSION$2  "two sentences"     <--- you test this one by its number
 LIVE       your draft

 Release  = move the name "production" to VERSION$2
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

> **If you know Databricks:** there, models and agents are packaged with MLflow and registered in Unity
> Catalog (earlier, in the Workspace registry). In Snowflake the agent is a database object that already
> has versions, so there is no packaging step. Models that you train yourself go in the Snowflake Model
> Registry. For the *prompt registry*, use agent versions, Git, and the small table in STEP 5.

## Build it

Run [18-version-and-release.sql](18-version-and-release.sql). You change one sentence in the file, create a
version, compare old and new, release, and go back. Then try the program in STEP 6.

## Check it

- `SHOW VERSIONS` shows two versions, and `production` is on the second one.
- After the rollback, `!production` gives the longer answer again.

## Common mistakes

| Mistake | Fix |
|---|---|
| The app asks for the agent without a version | Ask for `BREWNEST_ASSISTANT!production` |
| `CREATE OR REPLACE AGENT` in production | It deletes all versions. Use `ADD VERSION` |
| `agent_spec.yaml not found in source stage` | Wrong folder or file name in the stage |
| An error when you move the name | Snowflake's documentation is not consistent here. If moving fails, give the old version another name first (for example `previous`), then try again |

## Quiz

1. Why does the app use the name `production` and not `VERSION$2`?
2. You changed the text of `LOOK_UP_ORDER`. Does an agent rollback also bring back the old function?

<details><summary>Answers</summary>

1. You can release or go back without changing the app.
2. No. The version keeps the agent's spec, not the code of its tools. Keep functions in Git too.
</details>

**Next:** [Lesson 19: Give it to users](19-give-it-to-users.md)
