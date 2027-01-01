# Lesson 21: Masking and guardrails

**You will build:** rules that hide private data, and an alarm for attacks.
**File:** [21-masking-and-guardrails.sql](21-masking-and-guardrails.sql) · **Time:** about 45 minutes
**Edition:** STEP 1 and 5A work everywhere. The other steps need **Enterprise** or higher.

## Why

A support ticket contains a home address. Your analytics team reads tickets. They do not need the address.
And if the model never sees it, the model can never repeat it.

## See it

```
 INPUT                                                          OUTPUT
 customer text --> [hide private data] --> [guardrail] --> agent --> [check the answer] --> customer
                                                            |
                                               [row and column rules on the data]
```

### Block or mask?

| | Block | Mask |
|---|---|---|
| What happens | The request stops | The private part becomes `[EMAIL]` |
| Good for | Attacks, dangerous questions | Useful text that contains private data |
| Bad side | A normal customer may be refused | The answer can lose something useful |

### Check the input, the output, or both?

- **Input:** cheap, and stops problems early. It cannot see what the model will write.
- **Output:** the last chance before the customer reads it. It makes every answer slower.
- Start with the input and with data rules. Add an output check where a mistake is expensive.

### Do not refuse too much

A guardrail that blocks "My machine is **killing** me with this noise" is also a mistake. Test normal
questions too, and count both: attacks that came through, and customers who were refused for no reason.

That is why a new guardrail starts in **log mode**: it writes down what it would block, and changes
nothing. Read the log for a while, count the false alarms, and only then switch to blocking. The account
guardrail in STEP 5B has `mode: LOG` for this. It checks what the **tools** return, so test it with the
poisoned document from Lesson 20.

### The tools

| Tool | Protects | Edition |
|---|---|---|
| `AI_REDACT` | Free text | Any |
| Masking policy | A column | Enterprise |
| Row access policy | Rows | Enterprise |
| `guardrails: TRUE` | One model call, against harmful content | Any |
| Account guardrail | All agents, against prompt injection | Enterprise |

> **Other names you may hear:** *Llama Guard* is an open model that checks if a text is safe. It does
> the job of `guardrails: TRUE`.

## Build it

Run [21-masking-and-guardrails.sql](21-masking-and-guardrails.sql). In **STEP 4** you prove that Cortex Search ignores row
rules. Remember it when you design a search. In **STEP 5B** you may change a setting for the **whole
account**, so read the warning first.

## Check it

- Tickets T-02, T-05 and T-10 contain marks such as `[EMAIL]`.
- As the support role you see 3 orders and hidden emails, and the agent also says 3.
- The search shows the secret note, although the table hides it.

## Common mistakes

| Mistake | Fix |
|---|---|
| "AI_REDACT found everything" | It is a model. Check samples, and do not collect data you do not need |
| The rule seems not to work | Your other roles are active. `USE SECONDARY ROLES NONE` |
| Public and internal text in one search service | Two services, two permissions |
| Guardrail in `BLOCK` on the first day | Start with `LOG`, read the alarms, then decide |

## Quiz

1. Where does the masking rule work: in SQL, in the agent, or in the app?
2. Why is a filter in the agent not enough to protect internal documents?

<details><summary>Answers</summary>

1. Everywhere, because it belongs to the column.
2. Anyone with permission for the search service can call it directly, without the filter.
</details>

**Next:** [Lesson 22: Evaluate the agent](22-evaluate.md)
