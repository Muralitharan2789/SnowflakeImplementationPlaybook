"""F02 concurrency test: fire N queries at FC_BI_WH at the same time and report queuing.

Usage:
    python concurrency_test.py --connection fincore --n 16 --tag F02_CONC_1C

Needs: pip install "snowflake-connector-python>=3.6"
The connection name comes from ~/.snowflake/connections.toml (created by `snow connection add` in F01).
Each query filters a different month so they all really run (result cache is also turned off).
"""
import argparse
import time

import snowflake.connector

QUERY = """
SELECT b.REGION, t.CHANNEL, COUNT(*) AS TXN_COUNT, SUM(t.AMOUNT) AS TOTAL_AMOUNT
FROM FINCORE_SRC.CORE_BANKING.TRANSACTIONS t
JOIN FINCORE_SRC.CORE_BANKING.ACCOUNTS a ON a.ACCOUNT_ID = t.ACCOUNT_ID
JOIN FINCORE_SRC.CORE_BANKING.BRANCHES b ON b.BRANCH_ID = a.BRANCH_ID
WHERE t.TXN_DATE >= '{start}'::DATE AND t.TXN_DATE < DATEADD(month, 1, '{start}'::DATE)
GROUP BY 1, 2
"""


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--connection", default="fincore")
    p.add_argument("--warehouse", default="FC_BI_WH")
    p.add_argument("--n", type=int, default=16)
    p.add_argument("--tag", required=True, help="QUERY_TAG, e.g. F02_CONC_1C")
    args = p.parse_args()

    conn = snowflake.connector.connect(
        connection_name=args.connection,
        warehouse=args.warehouse,
        session_parameters={"QUERY_TAG": args.tag, "USE_CACHED_RESULT": False},
    )
    try:
        # Months are generated here (not user input), so formatting them into the SQL is safe.
        months = [f"{2024 + (i // 12) % 3}-{(i % 12) + 1:02d}-01" for i in range(args.n)]
        started = time.time()
        query_ids = []
        for m in months:
            cur = conn.cursor()
            cur.execute_async(QUERY.format(start=m))
            query_ids.append(cur.sfqid)
        print(f"Submitted {len(query_ids)} queries to {args.warehouse} with tag {args.tag}")

        pending = set(query_ids)
        while pending:
            for qid in list(pending):
                status = conn.get_query_status(qid)
                if not conn.is_still_running(status):
                    pending.discard(qid)
                    if conn.is_an_error(status):
                        print(f"  {qid} FAILED: {status.name}")
            if pending:
                print(f"  {len(pending)} still running/queued after {time.time() - started:.0f}s")
                time.sleep(5)
        print(f"All done in {time.time() - started:.0f}s. Now run section 3c of 01_lab.sql.")
    finally:
        conn.close()


if __name__ == "__main__":
    main()
