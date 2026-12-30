# Lesson 23: Optimise prompts and models

**You will build:** your own AI function, a better version, and an automatic search for the best one.
**File:** [23-optimise.sql](23-optimise.sql) · **Time:** about 40 minutes, plus waiting · **Edition:** any
**Cost:** STEP 4 calls models many times. It is optional.

## Why

You change a word in the prompt, test it on three messages, and change it again. After an hour you do not
know if it is better. With examples and a metric, a program can do this work, and prove the result.

## See it

```
 prompt --> test on the examples --> read the mistakes --> write a better prompt --+
   ^                                                                                |
   +--------------------------------------------------------------------------------+
```

**DSPy** made this idea popular. It is a Python library: you describe input, output and metric, and the
library writes the prompt. Snowflake has the idea built in, as **AI Function Optimization**. You need the
same three things in both: **examples, a metric, and patience**.

### Quality, speed, cost

You rarely get all three. Decide first what is good enough:

| Lever | Quality | Speed | Cost |
|---|---|---|---|
| Better prompt | ++ | same | same |
| Smaller model | maybe lower | ++ | ++ |
| Fewer or shorter chunks | sometimes better | + | + |
| Shorter answers (`max_tokens`) | watch it | + | + |
| Batch at night (Lesson 4) | same | not important | + |

A good order: first improve the prompt, then try a smaller model with the better prompt.

### Do not fool yourself

The optimiser learns the examples. If you test with the same examples, the result looks too good. Keep
some examples that it never sees, as in the last query.

## Build it

Run [23-optimise.sql](23-optimise.sql). Write down the score of the lazy prompt and of your own prompt. If you
run STEP 4, compare it with **your** prompt and not with the lazy one.

## Check it

| Version | Exact match |
|---|---|
| Lazy prompt | |
| My prompt | |
| Optimised (optional) | |

## Common mistakes

| Mistake | Fix |
|---|---|
| Wrong labels in the examples | Look at each "mistake" first. Sometimes the model is right |
| `exact_match` for long answers | Use `llm_judge` for free text |
| Taking the best score at any price | Take the cheapest version that is good enough |

## Quiz

1. Why must examples be correct before you start?
2. Version A: 97%, cost 1.0. Version B: 98%, cost 6.0. Which one for a million tickets?

<details><summary>Answers</summary>

1. The optimiser would learn your mistakes.
2. Usually A. Choose B only if that one percent is worth five times the money.
</details>

**Next:** [Lesson 24: Monitor and control cost](24-monitor.md)
