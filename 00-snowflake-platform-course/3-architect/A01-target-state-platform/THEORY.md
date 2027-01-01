# A01 Theory: Snowflake Architecture and Target-State Platform Design

**Reading time: about 40 minutes.** This is the theory part of A01. The hands-on lab (rebuild FinCore from one
deployable blueprint) is not built yet. Everything here uses the objects you create in Foundations, so you can check
each point in your own account.

**After reading you can:** explain how Snowflake works in 2 minutes, design a platform layout for a new client,
defend five common design decisions, and run a design review.

---

## 1. How Snowflake is built: three layers

```
┌──────────────────────────────────────────────────────────────────────┐
│ CLOUD SERVICES   login, access control, metadata, query optimizer,   │
│                  transactions, result cache                          │
├──────────────────────────────────────────────────────────────────────┤
│ COMPUTE          FC_LOAD_WH   FC_TRANSFORM_WH   FC_BI_WH   ...       │
│                  independent warehouses, each with a local cache     │
├──────────────────────────────────────────────────────────────────────┤
│ STORAGE          one copy of the data, compressed, columnar,         │
│                  in immutable micro-partitions                       │
└──────────────────────────────────────────────────────────────────────┘
```

| Layer | What it means for your design | How it is billed |
|---|---|---|
| Storage | All warehouses read the same data. You never copy data just to give a team its own compute | Per TB per month, including Time Travel and Fail-safe |
| Compute | Workloads can be isolated and sized separately. Each size up doubles the credits per hour (XS = 1, S = 2, M = 4) | Per second while running, 60-second minimum each time it starts |
| Cloud services | Handles planning and pruning before a warehouse does any work | Charged only for the part above 10% of the day's warehouse credits |

**Three consequences to remember**
1. **Micro-partitions are immutable.** An UPDATE writes new partitions and keeps the old ones for a while. That is why
   Time Travel and zero-copy cloning are possible, and why frequent small updates are expensive.
2. **Pruning depends on metadata.** Snowflake stores min/max values per column per partition. A filter on a
   well-ordered column skips most of the table (F03).
3. **There are three caches** (F05): the result cache (same query, unchanged data, no warehouse needed), the warehouse
   cache (local disk, lost when the warehouse suspends) and metadata (answers things like `COUNT(*)`).

---

## 2. The design decisions, top to bottom

### 2.1 Account strategy

| Option | Choose it when | Drawback |
|---|---|---|
| One account, environments split by database | Small team, light regulation | A mistake in account-level settings or roles affects production |
| **Separate accounts for prod and non-prod** | Regulated clients, or strict separation needed | Data refresh needs replication or sharing, because clones don't cross accounts |
| Accounts per region or business unit | Data residency rules, separate billing | More administration, and sharing between them must be designed |

All the accounts sit under one **organization**, which gives combined billing, replication and easier sharing.

**FinCore:** a bank should have separate prod and non-prod accounts. The labs use one account to keep them simple.

### 2.2 Database and schema layout

| Layer | FinCore database | Contents | Who reads it |
|---|---|---|---|
| Raw (bronze) | `FINCORE_RAW` | Data exactly as received, by source: `CORE_BANKING`, `CRM`, `CARDS` | Engineers only |
| Core (silver) | `FINCORE_CORE` | Cleaned and conformed, by subject: `BANKING`, `CARDS` | Engineers, some analysts |
| Analytics (gold) | `FINCORE_ANALYTICS` | Reporting tables and data products | Analysts, BI tools |
| Admin | `FINCORE_ADMIN` | Control tables, monitoring, baselines | Platform team |

- **Raw is organised by source, Core by business subject.** A source system can then be replaced without redesigning Core.
- **Why a database per layer:** each layer gets its own grants, retention, cloning and replication settings.
- **Keep raw data unchanged.** If a transformation is wrong, you rebuild from Raw without asking the source again.

### 2.3 Table types

| Type | Time Travel (Enterprise) | Fail-safe | Use for |
|---|---|---|---|
| Permanent | 0-90 days | 7 days | Core and Analytics data you can't easily rebuild |
| Transient | 0-1 day | None | Staging and anything you can reload |
| Temporary | 0-1 day | None | Work inside one session |

### 2.4 Workload isolation and warehouses

Give each workload its own warehouse, so a heavy load never slows a dashboard and each cost has an owner.

| Symptom | Fix | Reason |
|---|---|---|
| One query is slow and spills to disk | **Scale up** (bigger size) | It needs more memory |
| Queries are fast alone but queue at peak | **Scale out** (more clusters) | It needs more concurrency |
| One query scans the whole table | **Neither.** Fix the SQL or pruning | A bigger warehouse only hides the cost |

Don't go too far: 40 small warehouses sit mostly idle, and each one pays the 60-second minimum. Split by workload, and
split again only for a separate cost owner, size or SLA.

### 2.5 Security model

```
Users -> Functional roles (FR_ANALYST) -> Access roles (AR_CORE_R) -> Privileges
```

- Grant privileges to access roles only, never straight to users. A person changing jobs is then one role change.
- Use future grants so new tables are readable without another ticket.
- Add layers of protection: network policy, SSO and MFA, RBAC, then masking and row access policies on sensitive data.
- `ACCOUNTADMIN` is for a few named people. It should not own data or run pipelines.

### 2.6 Pipelines

| Need | Start with | Consider instead when |
|---|---|---|
| Daily or hourly files | `COPY INTO` run by a Task | Files arrive continuously: Snowpipe |
| Files within minutes | Snowpipe auto-ingest | Data is rows or events, not files: Snowpipe Streaming |
| Transformations with a freshness target | Dynamic Tables | You need procedural steps or external calls: Streams + Tasks |
| Many SQL models with tests and docs | dbt | Only a few simple steps: Tasks or Dynamic Tables |

### 2.7 Cost, recovery and operations

- **Cost:** 60-second auto-suspend as the default, a resource monitor, and tags for chargeback. A resource monitor covers
  warehouses only. Serverless features (Snowpipe, automatic clustering, Search Optimization) need budgets.
- **Recovery:** Time Travel handles human error. It does **not** cover a region outage, which needs replication to
  another account. Agree **RPO** (how much data you can lose) and **RTO** (how long you can be down) with the business.
- **Operations:** all objects created from code in Git. Nobody changes production by hand.

---

## 3. FinCore target state

```
 SOURCES              RAW                  CORE                ANALYTICS            CONSUMERS
 Core banking ─┐
 CRM          ─┼─> FINCORE_RAW ───> FINCORE_CORE ───> FINCORE_ANALYTICS ─┬─> BI dashboards
 Card events  ─┘   by source         by subject         data products    ├─> Partner bank (share)
                                                                         └─> AI: semantic view, agents
 Warehouse:        FC_LOAD_WH        FC_TRANSFORM_WH                       FC_BI_WH

 Across all layers: RBAC, masking, data quality checks, cost monitoring, Git deployment (FINCORE_ADMIN, FC_ADMIN_WH)
```

**Two-minute explanation for a client**
> "Your data is stored once. Loading, transformation and reporting each have their own compute, so they don't slow each
> other down, and you pay for each only while it runs. Data moves through three layers: as received, cleaned, and ready
> for business use. Analysts see only the last layer, with personal data masked. Everything is deployed from code, so we
> can rebuild or audit the platform at any time."

---

## 4. Five decisions written as ADRs

An **ADR** (Architecture Decision Record) is a short note on what was decided and why. A good one also says what you gave
up and when to look at the decision again.

| # | Decision | Why | What we give up | Review when |
|---|---|---|---|---|
| 1 | Separate prod and non-prod accounts | Limits the damage from mistakes, easier to audit | Clones can't cross accounts, so test data needs replication or sharing | Cost of running two accounts outweighs the risk |
| 2 | One database per layer | Separate grants, retention and replication | Longer object names, cross-database queries | More than about 10 business domains |
| 3 | One warehouse per workload | No contention, clear cost ownership | Some idle time on small warehouses | Any warehouse is under 20% used |
| 4 | Access roles and functional roles | Simple joiner and leaver process | More roles to manage | Role count becomes hard to audit |
| 5 | Dynamic Tables by default, Streams + Tasks by exception | Less code, dependencies handled for you | Less control over each step | Refreshes keep running as FULL, or lag targets are missed |

The thresholds (10 domains, 20%) are starting points, not Snowflake limits.

---

## 5. How to run a design review

The author sends the design and ADRs two days before. The meeting is 60 minutes: 10 to present, 40 for questions, 10 to
agree actions. Each finding is recorded as **must fix**, **should fix** or **accepted risk**, with an owner.

- [ ] **Requirements:** are data volume, freshness, users, RPO and RTO written down as numbers?
- [ ] **Isolation:** can a bad load slow down the dashboards?
- [ ] **Security:** who can see personal data, and how would you prove it to an auditor?
- [ ] **Cost:** what is the monthly estimate, and what stops an overspend, including serverless?
- [ ] **Recovery:** what happens after a wrong DELETE? After a region outage?
- [ ] **Change:** can the platform be rebuilt from Git? Who approves a production change?
- [ ] **Simplicity:** what could be removed without missing a requirement?

---

## 6. Check yourself

Answer out loud before opening each one.

<details><summary>1. Dashboards slow down every morning while data loads. What do you do?</summary>

First check whether they share a warehouse. If so, separate them. If the BI warehouse still queues at peak, add clusters.
Make it bigger only if single queries are slow and spilling.
</details>

<details><summary>2. Why not put everything in one database with a schema per layer?</summary>

It works for a small platform. Separate databases make it easier to set different grants, retention, cloning and
replication for each layer, which matters more as the platform grows.
</details>

<details><summary>3. A client says "we have Time Travel, so we have disaster recovery". What is wrong?</summary>

Time Travel recovers from human error inside the same account. It doesn't help if the region is down. That needs
replication to an account in another region, designed to agreed RPO and RTO targets.
</details>

<details><summary>4. The resource monitor is set to 50 credits, but the bill is higher. Why?</summary>

Resource monitors cover warehouses only. Snowpipe, automatic clustering, Search Optimization and other serverless
features are billed outside them. Use budgets and check the `*_HISTORY` views.
</details>

<details><summary>5. A 200M-row table is slow, and the team wants a Large warehouse. What do you ask first?</summary>

How many partitions are scanned out of the total? If it is nearly all of them, fix the filter or clustering first. A
bigger warehouse makes sense if the query really needs the data and is spilling.
</details>

<details><summary>6. When would you choose Streams + Tasks over a Dynamic Table?</summary>

When the pipeline has procedural steps, calls external systems, has side effects such as emails, or writes to a table
that other processes also write to.
</details>

---

## 7. See it in your own account (10 minutes, after F01)

```sql
SHOW WAREHOUSES LIKE 'FC_%';                -- workload isolation: size, auto_suspend, clusters, resource_monitor
SHOW DATABASES LIKE 'FINCORE_%';            -- layers and retention_time
SHOW SCHEMAS IN DATABASE FINCORE_RAW;       -- organised by source
SHOW SCHEMAS IN DATABASE FINCORE_CORE;      -- organised by subject
SHOW GRANTS TO ROLE FR_ANALYST;             -- access roles, not direct privileges (after F08)
```

**Next:** fill in the empty tables in
[platform_bootstrap_standard.md](../../1-foundations/F01-platform-bootstrap/worksheet/platform_bootstrap_standard.md) using
sections 2.2 and 2.4. Its question "why database-per-layer?" is ADR 2 above.
