# F08: RBAC Model

**Time:** 4 hrs | **Cost:** about 0.1 credits | **Depends on:** F01-F07

## Ticket
> FinCore's security team needs the access model before any real user logs in:
> - **Analysts** read the ANALYTICS layer only.
> - **Data engineers** build and change RAW, CORE and ANALYTICS objects.
> - **Auditors** read everything and the account's access history, and change nothing.
> - **The ingestion service** writes to RAW only, signs in with a key pair (no password), and is a SERVICE user.
> - Nobody gets privileges granted directly; everything goes through roles that can be reviewed.
> New tables must be visible to the right people automatically.

### Acceptance criteria
1. Access roles (`AR_*`) hold privileges. Functional roles (`FR_*`) hold only access roles. All `FR_*` roll up to `SYSADMIN`.
2. Future grants make new schemas, tables and views in each layer visible without anyone running a GRANT.
3. Objects in RAW/CORE/ANALYTICS/ADMIN are owned by `FR_DATA_ENGINEER`. CORE and ANALYTICS are **managed access** schemas.
4. `FR_AUDITOR` can read `SNOWFLAKE.ACCOUNT_USAGE` governance views.
5. `FC_INGEST_SVC` is a `TYPE = SERVICE` user with an RSA public key and default role `FR_INGEST_SVC`.
6. Persona tests: every persona can do what it should and is denied what it shouldn't.
7. Break/fix: an analyst who can't see a new schema, and an analyst who can see too much, both fixed.
8. `03_prove.sql` returns all `PASS`.

## Skip Test (30 minutes, no docs, no AI)
1. Draw (in text) access roles vs functional roles for FinCore and explain why you'd separate them.
2. Write the grants that let a role read every current **and future** table and view in a database.
3. You have `GRANT SELECT ON FUTURE TABLES IN DATABASE D` for role A, and `GRANT SELECT ON FUTURE TABLES IN SCHEMA D.S` for role B. A new table is created in `D.S`. Who can read it?
4. Which system role creates roles, which grants privileges, and why shouldn't you do either as ACCOUNTADMIN?
5. What does a managed access schema change, and who can grant on objects inside it?

Pass = all correct, then run `90_fast_forward.sql` (it includes the ownership repair and the break/fix end state), and create the service user (step 6 below) or `03_prove.sql` C5 fails. Answers: `solutions/`.

## Steps
1. [ ] Read the role design at the top of `01_lab.sql`, then run its **Step 0** ownership check (SYSADMIN must own the FINCORE_* databases and schemas).
2. [ ] Sections 1-2: create roles (USERADMIN) and build the hierarchy (SECURITYADMIN).
3. [ ] Section 3: warehouse access roles.
4. [ ] Section 4: layer access roles. RAW is written out for you; `YOUR TURN 1` turns it into a loop for all layers.
5. [ ] Section 5: ownership to `FR_DATA_ENGINEER`, managed access (`YOUR TURN 2`).
6. [ ] Section 6: auditor + service user. Generate the key pair in Git Bash first:
   ```bash
   mkdir -p ~/.snowflake/keys && cd ~/.snowflake/keys
   openssl genrsa 2048 | openssl pkcs8 -topk8 -inform PEM -out fc_ingest_svc.p8 -nocrypt
   openssl rsa -in fc_ingest_svc.p8 -pubout -out fc_ingest_svc.pub
   cat fc_ingest_svc.pub      # paste the lines between BEGIN/END (no headers) into the lab
   ```
   **Never put the `.p8` private key in this repo, a chat or a ticket.** (The repo's `.gitignore` blocks `*.p8` as a safety net.)
7. [ ] Section 7: persona test harness, then run the tests.
8. [ ] `02_break_fix.sql`: two access tickets.
9. [ ] `03_prove.sql`. All `PASS`.
10. [ ] Fill in `worksheet/rbac_model.md`.

## Things to watch
- **Use the right admin role.** `USERADMIN` creates users and roles, `SECURITYADMIN` grants, `SYSADMIN` owns objects. `ACCOUNTADMIN` is for account settings and billing only. Using it day to day is the most common audit finding.
- **Schema-level future grants override database-level ones** for that schema. This is the cause of the break/fix "I can't see the new table" ticket.
- **Future grants only cover objects created after the grant.** Existing objects need `ON ALL ...` too.
- **Ownership is a privilege like any other.** Whoever owns an object can grant on it, unless the schema is managed access.
- **Company account?** Creating users or roles may need your security team's approval. The `FC_`/`FR_`/`AR_` names keep everything easy to find and remove.

## Stretch goals
- Rebuild the access roles as **database roles** (`CREATE DATABASE ROLE FINCORE_RAW.R`). What do you gain? (Hint: they travel with the database when it's shared or replicated: P09 and A05.)
- Add a network policy that only lets `FC_INGEST_SVC` sign in from one IP range (you'll do this properly in A02).

## After F08
From the Practitioner stage on, labs run as `FR_DATA_ENGINEER` (and other personas where the lesson says so), not as SYSADMIN.

## Notes
(write what you learn here)
