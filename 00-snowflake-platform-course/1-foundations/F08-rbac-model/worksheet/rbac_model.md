# Worksheet: RBAC Model Template

## 1. Role layers
```
Users ──> Functional roles (FR_*) ──> Access roles (AR_*) ──> Privileges on objects
                    │
                    └──> SYSADMIN (all FR_* roll up here)
```

## 2. Functional roles
| Role | Who | Access roles | Can't do (on purpose) |
|---|---|---|---|
| FR_ANALYST | | | |
| FR_DATA_ENGINEER | | | |
| FR_AUDITOR | | | |
| FR_INGEST_SVC | | | |

## 3. Access roles per layer
| Access role | Database | Privileges (current + future) |
|---|---|---|
| AR_RAW_R | | |
| AR_RAW_RW | | |
| AR_CORE_R / RW | | |
| AR_ANALYTICS_R / RW | | |
| AR_ADMIN_RW | | |
| AR_WH_* | | |

## 4. Admin role usage
| Task | Role | Never use |
|---|---|---|
| Create users / roles | USERADMIN | ACCOUNTADMIN |
| Grant privileges | SECURITYADMIN | |
| Own databases / schemas | SYSADMIN | |
| Own tables / views / pipelines | | |
| Billing, account parameters | ACCOUNTADMIN | |

## 5. Rules
1. No privilege is granted directly to a user or a functional role, only to access roles.
2. Every grant comes in pairs: `ON ALL` + `ON FUTURE`.
3. No schema-level future grants unless written down here (why: ________________).
4. CORE and ANALYTICS schemas are managed access.
5. Service users are `TYPE = SERVICE`, key-pair only, one per integration.
6.

## 6. Service users
| User | Role | Auth | Key rotation | Network policy (A02) |
|---|---|---|---|---|
| FC_INGEST_SVC | FR_INGEST_SVC | key pair | | |

## 7. Break/fix lessons
- Ticket 1 root cause and fix:
- Ticket 2 root cause and fix:
- My choice for FINANCE (remove the schema-level future grant, or add one for AR_ANALYTICS_R) and why:

## 8. Quarterly access review query
```sql
```
