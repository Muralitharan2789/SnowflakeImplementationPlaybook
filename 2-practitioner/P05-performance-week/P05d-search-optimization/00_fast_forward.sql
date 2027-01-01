-- P05d fast-forward: adds the three targeted search methods to TXN_2025 (used by the P05f clinic).
-- The build runs in the background (serverless, about 1-3 credits). Check progress with SHOW TABLES.
USE ROLE FR_DATA_ENGINEER;
USE WAREHOUSE FC_PERF_WH;

ALTER TABLE FINCORE_RAW.PERF_LAB.TXN_2025 ADD SEARCH OPTIMIZATION
  ON EQUALITY(ACCOUNT_ID), SUBSTRING(TXN_REFERENCE), EQUALITY(META:device.id);

SHOW TABLES LIKE 'TXN_2025' IN SCHEMA FINCORE_RAW.PERF_LAB;   -- search_optimization_progress -> 100
