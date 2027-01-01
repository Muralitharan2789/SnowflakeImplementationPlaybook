/* =====================================================================================================
   F04 · 02_break_fix.sql : The Saturday incident
   -----------------------------------------------------------------------------------------------------
   PART 1 saves a baseline (what "correct" looks like). PART 2 is the incident. Run both, then restore.

   CHALLENGE (40 min, no hints):
     Restore FINCORE_RAW.CORE_BANKING.TRANSACTIONS and FINCORE_RAW.CORE_BANKING.BRANCHES to exactly how they were
     before the incident. Readers must never see a half-restored table.
     Then write the incident timeline in the lesson worksheet (what happened, how you found it, how you restored it, how
     long it took).
   03_prove.sql compares against the baseline.
   ===================================================================================================== */
USE ROLE SYSADMIN;
USE WAREHOUSE FC_TRANSFORM_WH;

-- ------------------------------ PART 1: baseline ------------------------------
CREATE OR REPLACE TABLE FINCORE_ADMIN.OPS.F04_BASELINE AS
SELECT CHANNEL, DATE_TRUNC('month', TXN_DATE) AS TXN_MONTH, COUNT(*) AS N, SUM(AMOUNT) AS TOTAL
FROM FINCORE_RAW.CORE_BANKING.TRANSACTIONS
GROUP BY 1, 2;

-- ------------------------------ PART 2: the incident (don't read, just run) ------------------------------
UPDATE FINCORE_RAW.CORE_BANKING.TRANSACTIONS SET AMOUNT = AMOUNT * 100
WHERE TXN_DATE BETWEEN '2025-03-01' AND '2025-03-31';

DELETE FROM FINCORE_RAW.CORE_BANKING.TRANSACTIONS
WHERE CHANNEL = 'UPI' AND TXN_DATE >= '2026-01-01';

DROP TABLE FINCORE_RAW.CORE_BANKING.BRANCHES;
CREATE TABLE FINCORE_RAW.CORE_BANKING.BRANCHES (BRANCH_ID INT, BRANCH_NAME STRING);
INSERT INTO FINCORE_RAW.CORE_BANKING.BRANCHES VALUES (1, 'placeholder');
-- -------------------------------------------------------------------------------------------------------------

-- Your investigation and restore here.
