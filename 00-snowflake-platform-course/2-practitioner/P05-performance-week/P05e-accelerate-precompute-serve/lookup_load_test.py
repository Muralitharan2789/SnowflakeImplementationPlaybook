"""P05e load test: fire N concurrent account-statement lookups at one warehouse.

Usage (from the playbook root folder):
    python 00-snowflake-platform-course/2-practitioner/P05-performance-week/P05e-accelerate-precompute-serve/lookup_load_test.py \
        --warehouse FC_BI_WH --table FINCORE_RAW.PERF_LAB.TXN_2025 --n 200 --tag P05E_LOAD_STD

Needs: pip install "snowflake-connector-python>=3.6"
The connection name comes from ~/.snowflake/connections.toml (created in F01).
Latency is read afterwards from QUERY_HISTORY by tag (lab Part C4), so this script only submits and waits.
"""
import argparse
import random
import re
import time

import snowflake.connector

QUERY = """
SELECT TXN_ID, TXN_TS, AMOUNT, CHANNEL
FROM {table}
WHERE ACCOUNT_ID = {account_id} AND TXN_TS >= '2025-10-01'
ORDER BY TXN_TS DESC
LIMIT 50
"""

# db.schema.table, letters/digits/underscore only: the table name is formatted into SQL, so validate it.
TABLE_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_$]*\.[A-Za-z_][A-Za-z0-9_$]*\.[A-Za-z_][A-Za-z0-9_$]*$")
WAREHOUSE_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_$]*$")


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--connection", default="fincore")
    p.add_argument("--role", default="FR_DATA_ENGINEER")
    p.add_argument("--warehouse", required=True)
    p.add_argument("--table", required=True, help="fully qualified, e.g. FINCORE_RAW.PERF_LAB.TXN_2025")
    p.add_argument("--n", type=int, default=200)
    p.add_argument("--tag", required=True, help="QUERY_TAG, e.g. P05E_LOAD_STD")
    p.add_argument("--seed", type=int, default=42, help="same seed = same accounts for both runs")
    args = p.parse_args()

    if not TABLE_RE.match(args.table):
        raise SystemExit("--table must look like DB.SCHEMA.TABLE")
    if not WAREHOUSE_RE.match(args.warehouse):
        raise SystemExit("--warehouse must be a plain identifier")

    conn = snowflake.connector.connect(
        connection_name=args.connection,
        role=args.role,
        warehouse=args.warehouse,
        session_parameters={"QUERY_TAG": args.tag, "USE_CACHED_RESULT": False},
    )
    try:
        rng = random.Random(args.seed)
        # Account ids are generated integers, not user input, so formatting them into the SQL is safe.
        accounts = [rng.randint(1, 1_500_000) for _ in range(args.n)]
        started = time.time()
        query_ids = []
        for account_id in accounts:
            cur = conn.cursor()
            cur.execute_async(QUERY.format(table=args.table, account_id=account_id))
            query_ids.append(cur.sfqid)
        print(f"Submitted {len(query_ids)} lookups to {args.warehouse} ({args.table}) with tag {args.tag}")

        pending = set(query_ids)
        failed = 0
        while pending:
            for qid in list(pending):
                status = conn.get_query_status(qid)
                if not conn.is_still_running(status):
                    pending.discard(qid)
                    if conn.is_an_error(status):
                        failed += 1
            if pending:
                print(f"  {len(pending)} still running/queued after {time.time() - started:.0f}s")
                time.sleep(2)
        print(f"All done in {time.time() - started:.0f}s, {failed} failed. Now run Part C4 of 01_lab.sql.")
    finally:
        conn.close()


if __name__ == "__main__":
    main()
