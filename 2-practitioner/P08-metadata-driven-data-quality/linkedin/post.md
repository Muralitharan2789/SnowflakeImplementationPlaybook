# LinkedIn post: metadata-driven data quality with Snowflake DMFs

Attach: `metadata-driven-dq.gif` (800x1000, about 2.5 MB, loops).
Run the SQL in a sandbox first, then post only what you saw yourself.

---

## Post (copy from here)

Write rules as data, let two procedures do the work.

I have been practising a metadata-driven data quality pattern on Snowflake Data Metric Functions (DMFs).

Each rule is a row in a control table. Two procedures attach the checks and run them. Results go to an audit log, and a view shows the latest status per rule.

Add a rule = one INSERT. No new script.

This does not remove data quality code. It reduces repeated scripting, standardises how rules run, and gives one place to monitor.

Idea inspired by Sachin Mittal's write-up on cloudyard.in. [link]

How do you manage your data quality rules today: scripts, a tool, or a table?

#Snowflake #DataQuality #DataEngineering #LearningInPublic

---

## Notes

- Wording is deliberately short and in your own voice: one idea, one picture, one credit line. It does not walk through the blog's steps.
- "Reduces repeated scripting" is the accurate claim. Avoid "eliminates" or "replaces".
- The GIF marks which parts are custom (control table, two procedures) and which are native Snowflake (DMFs), so experienced readers will not ask what is built in.
- Not shown, so do not imply them: thresholds and severity levels. The current alert rule is zero-tolerance (count > 0). Say so in a comment if asked.
- Possible comment-section follow-up: "Next I connect Claude to this through Snowflake MCP."
