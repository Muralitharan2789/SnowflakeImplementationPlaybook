# F06: File Loading (CSV, JSON, Parquet)

**Time:** 3 hrs | **Cost:** about 0.2 credits | **Depends on:** F01

## Ticket
> FinCore's source systems drop files every night: customers as CSV, accounts as JSON, loans as Parquet.
> Load them into the RAW layer. A few bad rows must never stop the load, every rejected row must be kept for the
> source team, and nothing may be loaded twice. Next week the CRM team will add a column without telling us.
> Be ready for that.

### Acceptance criteria
1. Reusable file formats in `FINCORE_RAW.LANDING` for CSV, JSON and Parquet.
2. `FINCORE_RAW.CRM.CUSTOMERS`: 1,000,000 rows from the first file, typed columns.
3. All 3 bad rows captured in `FINCORE_RAW.LANDING.LOAD_REJECTS` with the error message and the raw record.
4. `FINCORE_RAW.CORE_BANKING.ACCOUNTS`: 1,500,000 rows as VARIANT, with source file name and row number for lineage.
5. `FINCORE_RAW.CORE_BANKING.LOANS`: 300,000 rows, table created **from the file's own schema**.
6. Re-running a load loads 0 files.
7. Break/fix: the new-column file is loaded, the new column is kept, and the old rows are unharmed (1,001,000 customers).
8. `03_prove.sql` returns all `PASS`.

## Skip Test (30 minutes, no docs, no AI)
Run `00_source_drop.sql` first, then:
1. Show the 3 bad customer rows and their errors **without loading anything**.
2. Load the customer files so good rows load and bad rows are skipped, then save the rejected rows to a table.
3. Load the Parquet loans into a table you didn't write DDL for.
4. Load the accounts JSON into a VARIANT column, adding the source file name and row number.

Pass = all 4 working, then run `90_fast_forward.sql`. Answers: `solutions/`.

## Steps
1. [ ] Run `00_source_drop.sql` (the simulated source systems deliver their files).
2. [ ] `01_lab.sql` section 1: file formats, and look inside the stage before loading.
3. [ ] Section 2: customers. Validate, load, capture rejects, then prove it won't load twice.
4. [ ] Section 3: accounts JSON with lineage columns (`YOUR TURN 1`).
5. [ ] Section 4: loans Parquet with `INFER_SCHEMA` (`YOUR TURN 2`).
6. [ ] Section 5: load monitoring with `COPY_HISTORY` (`YOUR TURN 3`).
7. [ ] `02_break_fix.sql`: the surprise column.
8. [ ] `03_prove.sql`. All `PASS`.
9. [ ] Fill in `worksheet/loading_standards.md`.

## Things to watch
- **`ON_ERROR = CONTINUE` without reading the rejects is silent data loss.** Always pair it with `VALIDATE()` or `COPY_HISTORY`.
- **Load metadata is kept for 64 days.** COPY skips files it has already loaded. `FORCE = TRUE` re-loads them and creates duplicates. Use it only when you know zero rows from that file got in.
- **`VALIDATION_MODE` and `VALIDATE()` don't support COPY statements that transform data.** That's why customers use a plain COPY and the lineage columns come in the JSON load.
- **Files of 100-250 MB compressed load fastest in parallel.** One huge file uses one thread; thousands of tiny files add overhead.
- **Internal stage today, an external S3 stage (via a storage integration) in P01.** This account runs on AWS. The COPY is the same; only the stage definition changes.

## Stretch goals
- Load customers with `MATCH_BY_COLUMN_NAME` and `INCLUDE_METADATA` (file format with `PARSE_HEADER = TRUE`) so you get lineage columns without a transform.
- Query the staged Parquet directly (`SELECT $1:LOAN_ID ... FROM @stage`) and build an external-table-like view. When is that enough without loading?

## Notes
(write what you learn here)
