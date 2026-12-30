"""Lesson 19: call the agent from any program with the REST API.

    pip install requests
    python python/19_rest_api.py "My machine shows E-14."

Before the first run, follow python/00_service_user.sql to get SNOWFLAKE_ACCOUNT_URL and SNOWFLAKE_PAT.
"""
import os
import sys

import requests

RUN_PATH = "/api/v2/databases/BREWNEST_DB/schemas/AGENTS/agents/BREWNEST_ROUTER:run"


def ask(question):
    response = requests.post(
        os.environ["SNOWFLAKE_ACCOUNT_URL"].rstrip("/") + RUN_PATH,
        headers={
            "Authorization": f"Bearer {os.environ['SNOWFLAKE_PAT']}",
            "Content-Type": "application/json",
            "Accept": "application/json",
        },
        # stream=False waits for the full answer. A chat website would use True and show words as they arrive.
        json={"stream": False, "messages": [
            {"role": "user", "content": [{"type": "text", "text": question}]}]},
        timeout=180,
    )
    response.raise_for_status()
    return "\n".join(c["text"] for c in response.json()["content"] if c.get("type") == "text")


if __name__ == "__main__":
    print(ask(" ".join(sys.argv[1:]) or "My machine shows E-14."))
