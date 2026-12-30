# Lesson 3: Call and control a model

**You will build:** prompts that give useful, repeatable answers, JSON output, and a small chat.
**File:** [03-control-a-model.sql](03-control-a-model.sql) · **Time:** about 35 minutes · **Edition:** any

## Why

The support lead tried a chatbot once: "It wrote a long poem about coffee." The model was not broken.
Nobody had told it who it was, what it knew, or how long the answer should be.

## See it

### Three kinds of message

```
 system     rules from the builder       "You are the BrewNest assistant. Be brief."
 user       what the customer types      "My machine shows E-27"
 assistant  what the model said before   "E-27 means low pump pressure..."
```

Put your rules in the **system** message. Customer text goes in the **user** message, and you should
treat it as information, never as instructions. Lesson 20 shows what happens when this goes wrong.

### Four parts of a good prompt

| Part | Question it answers | Example |
|---|---|---|
| **Role** | Who are you? | You are a BrewNest support agent |
| **Context** | What do you know? | E-27 means low pump pressure |
| **Task** | What should you do? | Write a reply |
| **Format** | What should it look like? | Two sentences, end with a question |

### Two more techniques

- **Few-shot**: show two or three examples. Best for labels and fixed styles.
- **Chain-of-thought**: ask for the steps before the answer. It helps with rules that depend on each
  other. It also makes longer answers, so it costs more. Reasoning models do this without being asked.

### Settings

| Setting | Low value | High value | For support answers |
|---|---|---|---|
| `temperature` | Stable, plain | Varied, creative | 0 to 0.3 |
| `top_p` | Only very likely words | More words allowed | Leave the default |
| `max_tokens` | Short, may be cut off | Room for long answers | Set a sensible limit |

Some tools also have **top-k** (choose from the *k* most likely words). Snowflake's AI functions do not
offer it. The idea is the same as `top_p`: limit the choices.

## Build it

Run [03-control-a-model.sql](03-control-a-model.sql):

1. Compare a **weak and a strong prompt**.
2. Use **few-shot** examples to give tickets a priority.
3. Ask for **steps** on a refund question.
4. Change the **temperature** and look at token counts.
5. Return **JSON** with `response_format`, and read it with normal SQL.
6. Send a **chat history**, then remove part of it and see what the model forgets.

## Check it

- STEP 2: the ticket about the burning smell is **P1**.
- STEP 3: the refund is **$116.10** ($129.00 minus 10%).
- STEP 5: ticket T-01 has the error code **E-27**.

## Common mistakes

| Mistake | Better |
|---|---|
| "Do not be too long" | "Two sentences at most" |
| Asking for JSON in words and hoping | Use `response_format` |
| The answer stops in the middle | `max_tokens` is too small |
| Putting ten rules in one paragraph | Use short lines with labels |

## Quiz

1. You need the same ticket to get the same label each time. Which setting do you change first?
2. Which technique would you use to teach the model your company's five special ticket codes?

<details><summary>Answers</summary>

1. `temperature`, set to 0. Results become much more stable, although not guaranteed to be identical.
2. Few-shot: show one or two examples for each code.
</details>

**Next:** [Lesson 4: Use AI on table rows](04-ai-on-rows.md)
