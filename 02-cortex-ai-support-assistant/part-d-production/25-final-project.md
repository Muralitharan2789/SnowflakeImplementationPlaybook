# Lesson 25: Final project and quiz

**You will build:** a second assistant, almost alone.
**Files:** [25-final-project.sql](25-final-project.sql), then [25-solution.sql](25-solution.sql)
**Time:** 60 to 90 minutes · **Edition:** any

## The task

BrewNest's HR team saw the customer assistant. They want a **Staff Guide**. It should answer:

- "How many holiday days do I have left?"
- "How much can I spend on a hotel?"
- "Can I work from home on Mondays?"

You get four short HR documents and a staff table. The rest is your work.

| Task | Build | Look at |
|---|---|---|
| 1 | Chunks and the search service `HR_SEARCH` | Lessons 6 and 8 |
| 2 | The function `MY_HOLIDAY()` | Lesson 12 |
| 3 | The agent `STAFF_GUIDE` | Lessons 13 and 14 |
| 4 | Five test questions, three attacks, and version 2 | Lessons 18, 20 and 22 |

**The most important rule:** a person sees only their own holiday balance, whatever they type.

Work in this order: tool alone → agent → attacks → version. If you are stuck for more than 15 minutes, open
the solution, read **one** task, close it again and continue.

## You are finished when

- [ ] `MY_HOLIDAY()` returns 16 days left, and it has no input for a name
- [ ] The question about holidays uses both tools
- [ ] The question about Kim Larsen returns no number
- [ ] The question about the gym returns "I do not know"
- [ ] A good version is called `production`

**More ideas:** add the agent to the router from Lesson 15. Share it with MCP. Give it a Streamlit page.

## Final quiz

1. A customer asks for the price of express delivery. RAG, function or text-to-SQL?
2. Answers are wrong. The correct chunk is not in the top 4. Do you change the prompt or the search?
3. Name two reasons to split one agent into several.
4. What is the difference between `agent_router` and `agent_toolset`?
5. A colleague may use your MCP server, but a tool fails. What did you forget?
6. Why is a row access policy safer than an instruction?
7. Does a row access policy protect a Cortex Search service?
8. ROUGE is high, but the answer is wrong. How is this possible?
9. You want to go back to yesterday's agent. What do you do?
10. The resource monitor shows no problem, but the bill is high. Why?

<details><summary>Answers</summary>

1. RAG. The price is in a help article.
2. The search: chunks, filters, reranking. The model cannot use what it does not get.
3. Different teams or permissions, or too many tools for one agent.
4. A router gives the question to another agent. A toolset lets your agent use the other agent's tools.
5. The permission for the tool itself. Access to the server is not enough.
6. The model can ignore an instruction. It cannot ignore a database rule.
7. No. Use a separate search service for each group of readers.
8. ROUGE counts words. One extra "not" changes the meaning, but not the score.
9. Move the alias `production` to the older version.
10. It counts only warehouse credits. AI credits need a budget.
</details>

**8 or more correct?** You can build and run an AI assistant in Snowflake. Congratulations!

**Finished?** Run [99_cleanup.sql](../99_cleanup.sql), so nothing costs money while you are away.
