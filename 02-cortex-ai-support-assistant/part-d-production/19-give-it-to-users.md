# Lesson 19: Give it to users

**You will build:** three ways to use the assistant: a ready-made chat, your own app, and an API.
**Files:** [19-give-it-to-users.sql](19-give-it-to-users.sql), [streamlit_app.py](../app/streamlit_app.py),
[19_rest_api.py](../python/19_rest_api.py) · **Time:** about 50 minutes · **Edition:** any
**Needs:** `ACCOUNTADMIN` for one grant in STEP 3

## Why

Until now only you can use the assistant, and only with SQL. The support team wants a chat window.
Customers need a simple page. The mobile team wants an API.

## See it

| Way | For | Your work |
|---|---|---|
| **Snowflake CoWork** | Colleagues with a Snowflake login | Permissions only |
| **Streamlit app** | A page with your own design | About 100 lines of Python |
| **REST API** | Your website, mobile app, other systems | You build the screen |
| **Microsoft Teams** | Colleagues who live in Teams | An administrator of Microsoft 365 connects it |
| **Slack** | The same, for Slack | Preview feature: check the documentation first |
| **MCP** | Other AI apps | Lesson 16 |

Snowflake CoWork was called *Snowflake Intelligence* before. You may see both names. Teams and Slack are
only described here, because most learners do not have the administrator rights to try them.

### Whose permissions does the assistant use?

This is the most important question of this lesson.

```
 CoWork        --> the person who asks
 Streamlit     --> the role that OWNS the app   (the same for every visitor!)
 REST API      --> the user of the token        (the same for every request!)
```

So in an app or behind an API, two different customers can look the same to Snowflake. Our order tool
protects itself: it finds the user with `CURRENT_USER()` and shows nothing if it does not know them.

**For a public website** all your visitors share one token. Then `CURRENT_USER()` is always the service
user. Your website must log the customer in, and send the customer number to the tool **from your
server**, never from the chat text. Do not publish this app to real customers without that step.

### Token or login window?

| | Token (PAT) | OAuth for programs (M2M) | OAuth for people (on behalf of the user) |
|---|---|---|---|
| For | Your own scripts, tests | A server that talks to Snowflake | An app that people sign in to |
| Who is it? | One technical user | One technical identity from your login provider | The real person, with their own permissions |
| In this course | `python/00_service_user.sql` | Not built. Your login provider (for example Microsoft Entra ID or Okta) gives the program its token: Snowflake *External OAuth*, client credentials | Lesson 16 (Claude), CoWork |
| If it leaks | Remove it at once. A short end date helps | Change the client secret | It ends by itself soon |

**Keep secrets on the server.** A token or client secret must never be in a web page, a mobile app or a
chat bot's code that users can download. The browser talks to *your* server, and only your server talks
to Snowflake. The Teams and Slack connections in the table above do this for you. If you write your own
bot, it works the same way: the bot service holds the secret and calls the agent's REST API (STEP 4).

### How do you pay?

- **Pay per token** (we use this): no fixed cost, you pay for what you use.
- **Provisioned throughput**: you reserve capacity and pay for it all the time. It is for large, steady
  traffic that needs a sure response time.

Start with pay per token. Think about reserved capacity only when you can measure the traffic (Lesson 24).

## Build it

1. **STEP 1:** give permissions and test **as the support role**.
2. **STEP 2:** open CoWork and ask a question.
3. **STEP 3:** run the app on your computer, then in Snowflake.
4. **STEP 4:** call the API.

## Check it

- As `BREWNEST_SUPPORT`, the assistant answers without a warning.
- In the app, O-5001 is found and **O-5003 is not**. If O-5003 appears, do not share the app.
- A thumbs up creates a row in `FEEDBACK`.

## Common mistakes

| You see | Why | Fix |
|---|---|---|
| It works for you, not for colleagues | They have no permission for a tool | Grant everything in STEP 1 |
| The app finds no orders at all | No `READ SESSION`, or no row in `USER_ACCESS` | See STEP 3 |
| The app belongs to `ACCOUNTADMIN` | You created it with that role | Create it again with a small role |

## Quiz

1. Two people open the same Streamlit app. With whose role does it run?
2. Why is "customer number" not a normal text field in the chat?

<details><summary>Answers</summary>

1. With the role of the owner, for both.
2. Anyone could type the number of another customer. It must come from the login.
</details>

**Next:** [Lesson 20: Safe sources and risks](20-risks.md)
