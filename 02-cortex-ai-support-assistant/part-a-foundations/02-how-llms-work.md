# Lesson 2: How generative AI and language models work

**You will learn:** what a language model does, why it makes things up, and how to choose one.
**File:** [02-how-llms-work.sql](02-how-llms-work.sql) · **Time:** about 30 minutes · **Edition:** any

## Why

Every later decision (how to split documents, which model to use, how to stop wrong answers) comes
from a few facts about how models work. No mathematics is needed.

## See it

### Normal software and generative AI

| | Normal software | Generative AI |
|---|---|---|
| Who writes the rules | A programmer | Learned from examples |
| Same input, same output? | Yes | Not always |
| Good at | Exact work: totals, dates, permissions | Language: reading, writing, summarising |
| How you test it | Pass or fail | Score many examples (Lesson 22) |

**Rule for this course:** let the model handle *language*, and let SQL or Python handle *facts*.
The model never calculates a return date. A function does.

### What a model does

A **large language model** (LLM) has one skill: it reads some text and predicts the next piece.

```
"The machine shows an ..."  -->  error 71%   E-27 9%   orange 1% ...
                                   |
                     pick one, add it to the text, and repeat
```

Most models use a design called the **transformer**. Its main idea is **attention**: while it reads one
word, the model looks at all the other words to decide what this one means. In "The pump failed because
*it* was blocked", attention connects "it" to "the pump".

### Tokens and the context window

- A **token** is a piece of text, about three quarters of an English word. You pay per token, both for
  the text you send and for the text you get back.
- The **context window** is the most text a model can read at once. Your instructions, the documents,
  the chat history and the answer must all fit inside it.
- A model has **no memory** between calls. A chat works because the app sends the old messages again.

### Types of models

| Type | What it does | In this course |
|---|---|---|
| Chat (instruction) model | Follows instructions, writes text | `AI_COMPLETE` |
| Reasoning model | Thinks in steps before it answers. Slower, better at hard tasks | Agents |
| Embedding model | Turns text into numbers for search | `AI_EMBED`, Lesson 7 |
| Multimodal model | Also reads images | Lesson 5 |
| Open model (Llama) or closed model (Claude, GPT) | Open: anyone can download it. Closed: you use it through a service | Both run inside Snowflake |

### How to choose a model

Every serious model has a **model card**: a page that says what it was made for, its limits, its
licence, and its test results. Read four things: **intended use**, **context window**, **licence**, and
**languages**. Public sites such as Hugging Face show model cards for open models.

Then test on *your* questions. A high score in a public benchmark does not mean the model is good at
coffee machine support. Start with a small, fast model and move to a bigger one only if it fails.

> **Try models without SQL:** Snowsight has a **Cortex Playground** (**AI & ML → AI Studio → Cortex
> Playground → Try**). Ask the same question to two models side by side, and move the temperature and
> top-p sliders from Lesson 3. It is a preview feature and uses your warehouse and AI credits like SQL.

### What a model does not know

A model learns from text collected up to a certain day, its **knowledge cutoff**. Everything after that
day, and everything that was never public, is missing:

| It does not know | Example | Why |
|---|---|---|
| Recent events | A price change from last week | Happened after the cutoff |
| Your private data | BrewNest's returns policy, Maya's order | Never in its training text |
| Exact facts it saw rarely | The error code E-27 | Seen too few times to remember well |

Asking more cleverly does not fix this: no prompt can bring back a fact the model never saw. You must
**give the model the facts** in the prompt. That is the idea behind RAG.

### Hallucination, and why we need RAG

A model always predicts *something*. If it does not know your returns policy, it can still write a
confident answer. This is called a **hallucination**. You have three ways to give a model knowledge:

| Way | Good for | Problem |
|---|---|---|
| **Prompting**: paste the text into the question | One small document | Does not work for thousands of pages |
| **RAG**: search first, then paste only the best parts | Facts that change, private documents | You must build a good search |
| **Fine-tuning**: train the model more | Style, format, special language | Slow to update, poor for facts |

BrewNest's rules change and must be exact, so we use **RAG** (Retrieval-Augmented Generation).

## Build it

Run the four steps in [02-how-llms-work.sql](02-how-llms-work.sql):

1. **Count tokens** for four short texts.
2. **Watch the guessing**: run the same prompt twice and get two different endings.
3. **Compare three models** on one support question.
4. **See the problem**: ask about the returns policy without the policy, then with it.

## Check it

In STEP 4 the second answer must say **30 days** and **10%**. The first answer may be a guess, a
question or an apology. Only the second one has a source.

## Common mistakes

| Mistake | Better |
|---|---|
| Asking a model to add numbers or count days | Use SQL or a function |
| Choosing the biggest model for everything | Start small, measure, then decide |
| Thinking temperature 0 stops hallucinations | It only makes the guess more stable |

## Quiz

1. A customer's chat gets longer and longer. What happens to the cost of each new message, and why?
2. BrewNest changes its return window from 30 to 45 days. Is RAG or fine-tuning the better way to
   update the assistant?

<details><summary>Answers</summary>

1. It goes up. The model has no memory, so the app sends the old messages again and pays for them.
2. RAG. You replace one document. Fine-tuning needs new training and may still mix old and new facts.
</details>

**Next:** [Lesson 3: Call and control a model](03-control-a-model.md)
