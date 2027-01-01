"""Lesson 18: release a new version of the BrewNest assistant.

    python deploy/release.py                 uploads the spec, tests it, and stops
    python deploy/release.py --promote       the same, then moves the "production" name to it
    python deploy/release.py --database BREWNEST_TEST_DB

It uses your default Snowflake connection (~/.snowflake/connections.toml or config.toml).
Set SNOWFLAKE_CONNECTION_NAME to use another one.
"""
import argparse
import io
import json
import os
import re
from pathlib import Path

SPEC_FILE = Path(__file__).with_name("agent_spec.yaml")

# question -> a word that a correct answer must contain
SMOKE_TESTS = {
    "What does error E-31 mean?": "hot",
    "How many days do I have to return an accessory?": "45",
    "How many orders were returned in total?": "2",
}


def load_spec(database):
    """Read the spec and point it at the target database (dev, test or prod)."""
    text = SPEC_FILE.read_text(encoding="utf-8")
    return re.sub(r"\bBREWNEST_DB\b", database, text)


def newest_version(names):
    """VERSION$10 is newer than VERSION$9, so compare the numbers and not the text."""
    numbers = [int(m.group(1)) for n in names if (m := re.fullmatch(r"VERSION\$(\d+)", n))]
    if not numbers:
        raise RuntimeError("The agent has no named version.")
    return f"VERSION${max(numbers)}"


def answer_text(response):
    return " ".join(c.get("text", "") for c in response.get("content", []) if c.get("type") == "text")


def ask(session, agent, question):
    body = json.dumps({"messages": [{"role": "user", "content": [{"type": "text", "text": question}]}]})
    raw = session.sql("SELECT SNOWFLAKE.CORTEX.DATA_AGENT_RUN(?, ?)", params=[agent, body]).collect()[0][0]
    return answer_text(json.loads(raw))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--database", default="BREWNEST_DB")
    parser.add_argument("--promote", action="store_true")
    args = parser.parse_args()
    if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_$]*", args.database):
        raise SystemExit("This is not a valid database name.")

    from snowflake.snowpark import Session
    name = os.environ.get("SNOWFLAKE_CONNECTION_NAME")
    session = (Session.builder.config("connection_name", name) if name else Session.builder).getOrCreate()
    session.sql("USE ROLE BREWNEST_ADMIN").collect()
    session.sql("USE WAREHOUSE BREWNEST_WH").collect()

    agent = f"{args.database}.AGENTS.BREWNEST_ASSISTANT"
    folder = f"@{args.database}.AGENTS.DEPLOY_STAGE/brewnest_assistant"

    # 1. Upload the spec and create a version. Customers still use the old one.
    #    ADD VERSION FROM fails while a LIVE draft exists, so commit a leftover draft first.
    if any(row["name"] is None for row in session.sql(f"SHOW VERSIONS IN AGENT {agent}").collect()):
        session.sql(f"ALTER AGENT {agent} COMMIT COMMENT = 'Draft saved by release.py'").collect()
    session.file.put_stream(io.BytesIO(load_spec(args.database).encode()), f"{folder}/agent_spec.yaml",
                            auto_compress=False, overwrite=True)
    session.sql(f"ALTER AGENT {agent} ADD VERSION FROM {folder} COMMENT = 'Created by release.py'").collect()
    version = newest_version([row["name"] for row in session.sql(f"SHOW VERSIONS IN AGENT {agent}").collect()])
    print("New version:", version)

    # 2. Test exactly this version.
    failed = 0
    for question, expected in SMOKE_TESTS.items():
        answer = ask(session, f"{agent}!{version}", question)
        passed = expected.lower() in answer.lower()
        failed += not passed
        print("PASS" if passed else "FAIL", "|", question, "|", answer[:120])
    if failed:
        raise SystemExit(f"{failed} test(s) failed. Production was not changed.")

    # 3. Move the name "production" to the new version.
    if args.promote:
        session.sql(f"ALTER AGENT {agent} MODIFY VERSION {version} SET ALIAS = PRODUCTION").collect()
        print("PRODUCTION is now", version)
    else:
        print("Tests passed. Run again with --promote to release.")


if __name__ == "__main__":
    main()
