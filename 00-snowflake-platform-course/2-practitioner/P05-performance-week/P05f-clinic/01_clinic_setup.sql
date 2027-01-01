/* =====================================================================================================
   P05f · 01_clinic_setup.sql : the 10 cases + your answer sheet. Running section 1 starts the clock (90 min).
   ===================================================================================================== */
USE ROLE FR_DATA_ENGINEER;
USE WAREHOUSE FC_PERF_WH;
ALTER WAREHOUSE FC_PERF_WH SET WAREHOUSE_SIZE = 'XSMALL' ENABLE_QUERY_ACCELERATION = FALSE;


/* =====================================================================================================
   SECTION 1: The cases
   ===================================================================================================== */
CREATE OR REPLACE TABLE FINCORE_ADMIN.OPS.CLINIC_CASES (CASE_ID STRING, TITLE STRING, SLOW_SQL STRING);

INSERT INTO FINCORE_ADMIN.OPS.CLINIC_CASES VALUES
('C01', 'March 2026 spend by merchant category', $$
SELECT MERCHANT_CATEGORY, COUNT(*) AS TXNS, SUM(AMOUNT) AS AMT
FROM FINCORE_RAW.PERF_LAB.TXN
WHERE TO_VARCHAR(TXN_DATE) LIKE '2026-03%'
GROUP BY MERCHANT_CATEGORY$$),

('C02', 'Branch activity vs home-loan book, 10 Jan 2026', $$
SELECT a.BRANCH_ID, COUNT(DISTINCT t.TXN_ID) AS TXNS, COUNT(DISTINCT l.LOAN_ID) AS HOME_LOANS
FROM FINCORE_RAW.PERF_LAB.TXN t
JOIN FINCORE_RAW.PERF_LAB.ACCOUNTS a ON a.ACCOUNT_ID = t.ACCOUNT_ID
JOIN FINCORE_RAW.PERF_LAB.LOANS    l ON l.BRANCH_ID  = a.BRANCH_ID AND l.PRODUCT = 'HOME'
WHERE t.TXN_DATE = '2026-01-10'
GROUP BY a.BRANCH_ID$$),

('C03', 'Last transaction per account, June 2026', $$
SELECT ACCOUNT_ID, TXN_ID, TXN_TS, AMOUNT
FROM (SELECT t.*, ROW_NUMBER() OVER (PARTITION BY ACCOUNT_ID ORDER BY TXN_TS DESC, TXN_ID DESC) AS RN
      FROM FINCORE_RAW.PERF_LAB.TXN t
      WHERE TXN_DATE BETWEEN '2026-06-01' AND '2026-06-30')
WHERE RN = 1$$),

('C04', 'H1 2026 totals by transaction type plus grand total', $$
SELECT 'DEBIT' AS TXN_GROUP, COUNT(*) AS TXNS, SUM(AMOUNT) AS AMT
FROM FINCORE_RAW.PERF_LAB.TXN WHERE TXN_DATE BETWEEN '2026-01-01' AND '2026-06-30' AND TXN_TYPE = 'DEBIT'
UNION
SELECT 'CREDIT', COUNT(*), SUM(AMOUNT)
FROM FINCORE_RAW.PERF_LAB.TXN WHERE TXN_DATE BETWEEN '2026-01-01' AND '2026-06-30' AND TXN_TYPE = 'CREDIT'
UNION
SELECT 'ALL', COUNT(*), SUM(AMOUNT)
FROM FINCORE_RAW.PERF_LAB.TXN WHERE TXN_DATE BETWEEN '2026-01-01' AND '2026-06-30'$$),

('C05', 'Transactions on each fraud-alert date', $$
SELECT d.ALERT_DATE, COUNT(t.TXN_ID) AS TXNS
FROM (SELECT DISTINCT ALERT_DATE FROM FINCORE_RAW.PERF_LAB.FRAUD_ALERTS) d
JOIN FINCORE_RAW.PERF_LAB.TXN t ON TO_VARCHAR(t.TXN_DATE, 'YYYY-MM-DD') = d.ALERT_DATE
GROUP BY d.ALERT_DATE$$),

('C06', 'Risk band mix, February 2026', $$
SELECT FINCORE_RAW.PERF_LAB.RISK_BAND(AMOUNT, CHANNEL, MERCHANT_CATEGORY) AS BAND, COUNT(*) AS TXNS
FROM FINCORE_RAW.PERF_LAB.TXN
WHERE TXN_DATE BETWEEN '2026-02-01' AND '2026-02-28'
GROUP BY 1$$),

('C07', 'One account''s 2025 history for an investigator', $$
SELECT TXN_ID, TXN_TS, AMOUNT
FROM FINCORE_RAW.PERF_LAB.TXN
WHERE ACCOUNT_ID = 777777 AND TXN_DATE BETWEEN '2025-01-01' AND '2025-12-31'$$),

('C08', 'All debits and credits for May 2026 (export)', $$
SELECT TXN_ID, ACCOUNT_ID, AMOUNT FROM FINCORE_RAW.PERF_LAB.TXN
WHERE TXN_DATE BETWEEN '2026-05-01' AND '2026-05-31' AND TXN_TYPE = 'DEBIT'
UNION
SELECT TXN_ID, ACCOUNT_ID, AMOUNT FROM FINCORE_RAW.PERF_LAB.TXN
WHERE TXN_DATE BETWEEN '2026-05-01' AND '2026-05-31' AND TXN_TYPE = 'CREDIT'$$),

('C09', 'How many transactions in H1 2025?', $$
SELECT COUNT(*) AS N
FROM (SELECT DISTINCT TXN_ID, ACCOUNT_ID, AMOUNT
      FROM FINCORE_RAW.PERF_LAB.TXN
      WHERE TXN_DATE BETWEEN '2025-01-01' AND '2025-06-30')$$),

('C10', 'Channel totals for 9 Sep 2025', $$
SELECT CHANNEL, COUNT(*) AS TXNS, SUM(AMOUNT) AS AMT
FROM FINCORE_RAW.PERF_LAB.TXN
WHERE TXN_DATE = '2025-09-09'
GROUP BY CHANNEL$$);

SELECT CASE_ID, TITLE, SLOW_SQL FROM FINCORE_ADMIN.OPS.CLINIC_CASES ORDER BY CASE_ID;
-- The clock is running. Tools: DIAGNOSE, MEASURE_QUERY, EXPLAIN, your worksheets.


/* =====================================================================================================
   SECTION 2: Your answer sheet
   -----------------------------------------------------------------------------------------------------
   One row per case. CAUSE = one code from 00_PLAN.md. FIX_SQL = your query (no trailing semicolon), or NULL for
   cause NONE. Re-run this whole section whenever you change an answer (it replaces the sheet).
   ===================================================================================================== */
CREATE OR REPLACE TABLE FINCORE_ADMIN.OPS.CLINIC_ANSWERS (CASE_ID STRING, CAUSE STRING, FIX_SQL STRING, NOTE STRING);

INSERT INTO FINCORE_ADMIN.OPS.CLINIC_ANSWERS VALUES
('C01', '<CAUSE>', $$<your SQL>$$, '<one line why>'),
('C02', '<CAUSE>', $$<your SQL>$$, ''),
('C03', '<CAUSE>', $$<your SQL>$$, ''),
('C04', '<CAUSE>', $$<your SQL>$$, ''),
('C05', '<CAUSE>', $$<your SQL>$$, ''),
('C06', '<CAUSE>', $$<your SQL>$$, ''),
('C07', '<CAUSE>', $$<your SQL>$$, ''),
('C08', '<CAUSE>', $$<your SQL>$$, ''),
('C09', '<CAUSE>', $$<your SQL>$$, ''),
('C10', '<CAUSE>', $$<your SQL>$$, '');

-- When the 90 minutes are up: run 02_grade.sql
