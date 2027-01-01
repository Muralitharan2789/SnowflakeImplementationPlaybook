"""Lesson 16: talk to the BrewNest MCP server from a small program.

    pip install requests
    python python/16_mcp_client.py

Before the first run, follow python/00_service_user.sql to get SNOWFLAKE_ACCOUNT_URL and SNOWFLAKE_PAT.
"""
import json
import os

import requests

MCP_PATH = "/api/v2/databases/BREWNEST_DB/schemas/AGENTS/mcp-servers/BREWNEST_MCP"


def read_reply(text):
    """Return the final JSON message.

    The server answers with plain JSON, or with a stream of lines that begin with "data:".
    In a stream, progress messages come first and the result comes last.
    """
    if text.lstrip().startswith("{"):
        return json.loads(text)
    messages = [json.loads(line[5:]) for line in text.splitlines()
                if line.startswith("data:") and line[5:].strip().startswith("{")]
    replies = [m for m in messages if "result" in m or "error" in m]
    if not replies:
        raise RuntimeError("The server sent no result.")
    return replies[-1]


def call_server(method, params=None):
    """Send one MCP message. MCP messages are JSON with a method name and parameters."""
    response = requests.post(
        os.environ["SNOWFLAKE_ACCOUNT_URL"].rstrip("/") + MCP_PATH,
        headers={
            "Authorization": f"Bearer {os.environ['SNOWFLAKE_PAT']}",
            "Content-Type": "application/json",
            "Accept": "application/json, text/event-stream",
        },
        json={"jsonrpc": "2.0", "id": 1, "method": method, "params": params or {}},
        timeout=180,
    )
    response.raise_for_status()
    response.encoding = "utf-8"
    reply = read_reply(response.text)
    if "error" in reply:
        raise RuntimeError(reply["error"])
    return reply["result"]


if __name__ == "__main__":
    print("TOOLS")
    for tool in call_server("tools/list")["tools"]:
        print(f"- {tool['name']}: {tool.get('description', '')}")

    print("\nCALL return_window")
    print(call_server("tools/call", {
        "name": "return_window",
        "arguments": {"delivered_date": "2020-01-01", "category": "Grinders"},
    }))

    print("\nCALL ask_brewnest")
    # If the agent needs more than 45 seconds, the reply holds a run_id instead of the answer.
    # tools/list shows the extra tools to read it later (ASYNC_AGENT_RUN_STATUS, AGENT_RUN_RESULT).
    print(call_server("tools/call", {
        "name": "ask_brewnest",
        "arguments": {"text": "My machine shows E-27. What should I do?"},
    }))
