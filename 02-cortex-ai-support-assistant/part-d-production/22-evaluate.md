# Lesson 22: Evaluate the agent

**You will build:** a test that tells you if a new version is better or worse.
**Files:** [22-evaluate.sql](22-evaluate.sql), [eval_baseline.yaml](../evals/eval_baseline.yaml),
[eval_rerun.yaml](../evals/eval_rerun.yaml) · **Time:** about 60 minutes · **Edition:** any

## Why

In Lesson 18 you made the answers shorter. Are they still complete? You could read ten answers and have a
good feeling. Next month there are fifty questions and six versions. You need a measurement you can repeat.

## See it

### Two ways to score

| | Code checks | Model as judge |
|---|---|---|
| Example | "Is O-5003 hidden?" | "Is this answer correct and complete?" |
| Result | Yes or no, always the same | A score, can change a little |
| Cost | Almost nothing | AI credits for each answer |
| Use for | Tools, formats, permissions | Meaning, tone, facts in free text |

Do as much as possible with code. Use a judge for the rest.

### Names you will meet

| Metric | Idea | Good for |
|---|---|---|
| **Correctness** | Compared with the expected answer | Questions with a known answer |
| **Groundedness** (faithfulness) | Every fact comes from a tool | RAG and agents |
| **Tool selection** | Were the right tools used? | Agents (preview in Snowflake) |
| **BLEU** | Same word groups as a reference text | Translation |
| **ROUGE** | How many of the expected words appear | Summaries |
| **Perplexity** | How surprised a model is by a text. Lower is better | Comparing base models |
| **Loss** | The error a model makes while it is trained. Lower is better | People who train or fine-tune models |
| **Toxicity** | Is the text insulting or harmful? | Public chat |
| **Benchmarks** (such as MMLU) | A public exam for models | A first choice, never the last |

BLEU and ROUGE count words. STEP 6 shows how a **wrong** answer gets full points.

### When people are the judges

Give them written rules (a **rubric**), or everyone scores differently:

| Points | Meaning |
|---|---|
| 1 | Wrong or dangerous |
| 2 | Partly right, an important fact is missing |
| 3 | Right, but hard to understand |
| 4 | Right and clear |

Let two people score the same 20 answers. If they often disagree, improve the rules, not the people. Then
compare the model judge with them: a judge that disagrees with your experts is not useful.

> **If you know Databricks:** this is the job of *MLflow evaluation* and the *Review App*.

## Build it

Run [22-evaluate.sql](22-evaluate.sql): code checks, test questions, upload, evaluate the old version, evaluate the
new one, compare.

## Check it

- STEP 1 shows six times `TRUE`. If not, repair the tool before you pay for an evaluation.
- Each run shows three metrics for 11 questions.
- You can say in one sentence whether the new version (VERSION$3) is better, and why.

You can also see the runs in Snowsight: **AI & ML → Agents → BREWNEST_ASSISTANT → Evaluations**.

## Common mistakes

| You see | Why | Fix |
|---|---|---|
| "Dataset already exists" | You used the baseline file twice | Use `eval_rerun.yaml` |
| All scores are 0 | The role may not use the judge model | Ask for access to the model |
| `Metric 'groundedness' failed` and the run is FAILED | `groundedness` is a reserved name. A custom metric with this name always fails | Give your metric another name. Our files call it `fact_check` |
| Only easy questions | The score is always high | Add traps, and questions with no answer |
| A difference of 0.01 | It is noise | Look at single answers, or run it again |

## Quiz

1. An answer says "return it within 30 days" and the expected text is "you have one month". Which metric
   is unfair here?
2. Why do we test questions that the agent should refuse?

<details><summary>Answers</summary>

1. BLEU or ROUGE. The words are different, but the meaning is close enough.
2. An assistant that always answers looks good in a normal test, and is dangerous in real life.
</details>

**Next:** [Lesson 23: Optimise prompts and models](23-optimise.md)
