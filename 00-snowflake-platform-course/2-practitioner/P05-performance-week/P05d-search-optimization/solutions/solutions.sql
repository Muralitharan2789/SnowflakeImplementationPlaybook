/* P05d solutions: try first, then compare. */

-- Same role as the lab: objects created here must be owned by FR_DATA_ENGINEER, never ACCOUNTADMIN.
USE ROLE FR_DATA_ENGINEER;
USE WAREHOUSE FC_PERF_WH;

/* ===== Skip Test answers =====
   1. SELECT SYSTEM$ESTIMATE_SEARCH_OPTIMIZATION_COSTS('db.s.t', 'EQUALITY(ACCOUNT_ID), SUBSTRING(TXN_REFERENCE)');
      ALTER TABLE db.s.t ADD SEARCH OPTIMIZATION ON EQUALITY(ACCOUNT_ID), SUBSTRING(TXN_REFERENCE);
   2. (a) yes, selective equality.  (b) no: UPI rows are in every partition.  (c) no: 10% of rows match, spread
      across all partitions; the access path can't rule partitions out.  (d) no: the function hides the column;
      store/compare in one case instead.  (e) yes, with EQUALITY(META:device.id) configured (VARIANT field
      equality, cast to STRING is supported, VERIFY the exact cast list for your edition).
   3. Search Optimization. A clustering key on ACCOUNT_ID would re-sort the table and destroy date pruning for the
      dashboards (P05c break/fix). SOS adds a separate access path and leaves the date order untouched.
   4. SHOW TABLES -> search_optimization_progress (100 = done), search_optimization_bytes;
      INFORMATION_SCHEMA.SEARCH_OPTIMIZATION_HISTORY(...) or ACCOUNT_USAGE.SEARCH_OPTIMIZATION_HISTORY -> credits.
   5. No. A full scan of ~10 partitions is already fast and cheap; SOS would add build, storage and maintenance
      cost for almost no saving. (Revisit if the table grows by 100x.)
*/

-- ===== YOUR TURN 1 =====
SHOW TABLES LIKE 'TXN_2025%' IN SCHEMA FINCORE_RAW.PERF_LAB;
SELECT "name", ROUND("bytes" / POWER(1024, 3), 2) AS GB FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()));
/* a) The copy doubles storage for those rows (~1 GB more here; on the real 100M+ table, several GB).
   b) A sync pipeline: stream on TXN_2025 + task (or a dynamic table) that inserts new rows and re-sorts
      periodically, plus monitoring of that pipeline. Applications must also know to query the copy.
   c) No. L2 and L3 need their own copies sorted by reference or device. A copy per access path doesn't scale. */

-- ===== YOUR TURN 2 =====
ALTER TABLE FINCORE_RAW.PERF_LAB.TXN_2025 ADD SEARCH OPTIMIZATION
  ON EQUALITY(ACCOUNT_ID), SUBSTRING(TXN_REFERENCE), EQUALITY(META:device.id);

-- ===== YOUR TURN 3 =====
/* L5 CHANNEL = 'UPI': not configured, and even if it were, UPI rows are in every partition: nothing to skip.
   L6 '%SWIGGY%': SUBSTRING is configured, but 10% of rows match and they're spread everywhere: every partition
      might contain a match, so nothing is pruned. SOS is for needles, not for haystacks.
   L7 CUSTOMERS.EMAIL: the table is only a handful of partitions; a full scan costs milliseconds.
   Typical results (TXN_2025 has roughly 150-250 partitions):
     L2 unique reference      ~100% -> 1 partition (<1%)
     L1 one account           ~100% -> ~10%   (its ~22 rows sit on ~22 different days = ~20 partitions)
     L3 device (per account)  ~100% -> ~10%   (same reason)
     L4 five accounts         ~100% -> ~40%   (5 x ~20 partitions, with overlap)
     L5, L6                   unchanged
     Date dashboard           unchanged (<1%)
   Partition selectivity, not row selectivity, decides the gain. For L1/L4 the account-sorted copy still prunes
   to <1%: if account lookups were THE main workload, a copy (or a DT/MV clustered by account) can beat SOS,
   at the cost of storage and a sync pipeline. For mixed needle lookups (reference, device, account), SOS wins. */

-- ===== Break/fix =====
-- YOUR TURN 1
DESCRIBE SEARCH OPTIMIZATION ON FINCORE_RAW.PERF_LAB.TXN_2025_BF;   -- EQUALITY on every eligible column
SHOW TABLES LIKE 'TXN_2025_BF' IN SCHEMA FINCORE_RAW.PERF_LAB;      -- search_optimization_bytes, progress

-- YOUR TURN 2: LOWER(TXN_REFERENCE) hides the column from the EQUALITY access path.
CALL FINCORE_ADMIN.OPS.MEASURE_QUERY('P05D_BF_QUERY_FIXED', $$
SELECT TXN_ID, ACCOUNT_ID, TXN_TS, AMOUNT FROM FINCORE_RAW.PERF_LAB.TXN_2025_BF
WHERE TXN_REFERENCE = UPPER('upi/fraud0000042/mule')$$);
-- The function is now on the literal, not on the column. (Upper-casing in the app is even better.)

-- YOUR TURN 3: drop everything not searched. Dropping individual methods keeps the two you need already
-- built (no rebuild); dropping all and re-adding rebuilds them (more credits). Use the expression ids or
-- method(target) from DESCRIBE:
ALTER TABLE FINCORE_RAW.PERF_LAB.TXN_2025_BF DROP SEARCH OPTIMIZATION
  ON EQUALITY(TXN_ID), EQUALITY(TXN_TS), EQUALITY(TXN_DATE), EQUALITY(TXN_TYPE), EQUALITY(CHANNEL),
     EQUALITY(AMOUNT), EQUALITY(CURRENCY), EQUALITY(MERCHANT_CATEGORY);
-- If DESCRIBE lists other targets in your account (e.g. META fields), drop those too, until only
-- EQUALITY(ACCOUNT_ID) and EQUALITY(TXN_REFERENCE) remain.
DESCRIBE SEARCH OPTIMIZATION ON FINCORE_RAW.PERF_LAB.TXN_2025_BF;
