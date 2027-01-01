/* F07 solutions: try first, then compare. */
USE ROLE SYSADMIN;
USE WAREHOUSE FC_TRANSFORM_WH;

-- ===== YOUR TURN 1 (first version, before the processor upgrade) =====
CREATE OR REPLACE VIEW FINCORE_CORE.CARDS.CARD_EVENTS AS
SELECT V:event_id::STRING                          AS EVENT_ID,
       V:event_ts::TIMESTAMP_TZ                    AS EVENT_TS,
       V:event_ts::TIMESTAMP_TZ::DATE              AS EVENT_DATE,
       V:decision::STRING                          AS DECISION,
       V:card.card_id::STRING                      AS CARD_ID,
       V:card.last4::STRING                        AS CARD_LAST4,
       V:card.network::STRING                      AS NETWORK,
       V:card.customer_id::NUMBER                  AS CUSTOMER_ID,
       V:merchant.merchant_id::STRING              AS MERCHANT_ID,
       V:merchant.name::STRING                     AS MERCHANT_NAME,
       V:merchant.mcc::STRING                      AS MCC,
       V:merchant.location.city::STRING            AS CITY,
       V:merchant.location.country::STRING         AS COUNTRY,
       V:merchant.location.geo.lat::FLOAT          AS LAT,
       V:merchant.location.geo.lon::FLOAT          AS LON,
       V:amount.value::NUMBER(18,2)                AS AMOUNT,
       V:amount.currency::STRING                   AS CURRENCY,
       V:risk.score::INT                           AS RISK_SCORE,
       ARRAY_SIZE(V:risk.rules_triggered)          AS RULES_COUNT,
       V:wallet.type::STRING                       AS WALLET_TYPE,
       _SOURCE_FILE
FROM FINCORE_RAW.CARDS.CARD_EVENTS_RAW;

-- ===== YOUR TURN 2 =====
CREATE OR REPLACE VIEW FINCORE_CORE.CARDS.CARD_EVENT_RULES AS
SELECT e.V:event_id::STRING        AS EVENT_ID,
       e.V:event_ts::TIMESTAMP_TZ  AS EVENT_TS,
       e.V:card.card_id::STRING    AS CARD_ID,
       r.INDEX                     AS RULE_POSITION,
       r.VALUE:rule_id::STRING     AS RULE_ID,
       r.VALUE:severity::STRING    AS SEVERITY,
       r.VALUE:description::STRING AS DESCRIPTION,
       e.V:risk.score::INT         AS RISK_SCORE
FROM FINCORE_RAW.CARDS.CARD_EVENTS_RAW e,
     LATERAL FLATTEN(INPUT => e.V:risk.rules_triggered) r;

-- ===== YOUR TURN 3 =====
SELECT COUNT(*) AS EVENTS_WITH_NO_RULES
FROM FINCORE_RAW.CARDS.CARD_EVENTS_RAW e,
     LATERAL FLATTEN(INPUT => e.V:risk.rules_triggered, OUTER => TRUE) r
WHERE r.VALUE IS NULL;

SELECT COUNT_IF(ARRAY_SIZE(V:risk.rules_triggered) = 0) FROM FINCORE_RAW.CARDS.CARD_EVENTS_RAW;   -- same number

-- ===== Break/fix 1: investigate =====
-- Compare path types per source day: this is the fastest way to see drift.
SELECT SPLIT_PART(e._SOURCE_FILE, '/', 3) AS SOURCE_DAY, f.PATH, TYPEOF(f.VALUE) AS JSON_TYPE, COUNT(*) AS N
FROM FINCORE_RAW.CARDS.CARD_EVENTS_RAW e,
     LATERAL FLATTEN(INPUT => e.V, RECURSIVE => TRUE) f
WHERE TYPEOF(f.VALUE) <> 'OBJECT' AND f.PATH NOT LIKE '%[%'
GROUP BY 1, 2, 3
ORDER BY 2, 1;
-- Findings:
--   event_ts        VARCHAR (ISO string)  ->  INTEGER (epoch MILLISECONDS)
--   merchant.mcc    renamed to merchant.category_code (MCC is NULL for all new events)
--   amount.value    DECIMAL               ->  VARCHAR ("1234.50"). The cast still works, so nothing visibly breaks.
--                   But it's still drift: the next change (e.g. "1,234.50") would break.
-- The epoch value cast with ::TIMESTAMP_TZ is read as SECONDS (or fails, depending on version), so you
-- get dates tens of thousands of years in the future, or the whole view errors.

-- ===== Break/fix 2: fixed views =====
CREATE OR REPLACE VIEW FINCORE_CORE.CARDS.CARD_EVENTS AS
WITH base AS (
  SELECT V, _SOURCE_FILE,
         CASE WHEN TYPEOF(V:event_ts) IN ('INTEGER', 'DECIMAL')
              THEN CONVERT_TIMEZONE('UTC', TO_TIMESTAMP_TZ(V:event_ts::NUMBER, 3))  -- scale 3 = milliseconds;
                                                                     -- UTC so EVENT_DATE doesn't depend on the session time zone
              ELSE TRY_TO_TIMESTAMP_TZ(V:event_ts::STRING)
         END AS EVENT_TS
  FROM FINCORE_RAW.CARDS.CARD_EVENTS_RAW
)
SELECT V:event_id::STRING                                            AS EVENT_ID,
       EVENT_TS,
       EVENT_TS::DATE                                                AS EVENT_DATE,
       V:decision::STRING                                            AS DECISION,
       V:card.card_id::STRING                                        AS CARD_ID,
       V:card.last4::STRING                                          AS CARD_LAST4,
       V:card.network::STRING                                        AS NETWORK,
       V:card.customer_id::NUMBER                                    AS CUSTOMER_ID,
       V:merchant.merchant_id::STRING                                AS MERCHANT_ID,
       V:merchant.name::STRING                                       AS MERCHANT_NAME,
       COALESCE(V:merchant.mcc, V:merchant.category_code)::STRING    AS MCC,
       V:merchant.location.city::STRING                              AS CITY,
       V:merchant.location.country::STRING                           AS COUNTRY,
       V:merchant.location.geo.lat::FLOAT                            AS LAT,
       V:merchant.location.geo.lon::FLOAT                            AS LON,
       TRY_TO_NUMBER(V:amount.value::STRING, 18, 2)                  AS AMOUNT,    -- works for number or string
       V:amount.currency::STRING                                     AS CURRENCY,
       V:risk.score::INT                                             AS RISK_SCORE,
       ARRAY_SIZE(V:risk.rules_triggered)                            AS RULES_COUNT,
       V:wallet.type::STRING                                         AS WALLET_TYPE,
       _SOURCE_FILE
FROM base;

CREATE OR REPLACE VIEW FINCORE_CORE.CARDS.CARD_EVENT_RULES AS
SELECT c.EVENT_ID, c.EVENT_TS, c.CARD_ID,
       r.INDEX                     AS RULE_POSITION,
       r.VALUE:rule_id::STRING     AS RULE_ID,
       r.VALUE:severity::STRING    AS SEVERITY,
       r.VALUE:description::STRING AS DESCRIPTION,
       c.RISK_SCORE
FROM FINCORE_RAW.CARDS.CARD_EVENTS_RAW e
JOIN FINCORE_CORE.CARDS.CARD_EVENTS c ON c.EVENT_ID = e.V:event_id::STRING,
     LATERAL FLATTEN(INPUT => e.V:risk.rules_triggered) r;
-- Reusing CARD_EVENTS keeps the timestamp fix in ONE place. (A join on a 220k-row view is cheap. At scale you'd
-- materialize CARD_EVENTS as a Dynamic Table in P02 and flatten from that.)

-- ===== Break/fix 3: drift check =====
SELECT SPLIT_PART(_SOURCE_FILE, '/', 3)                               AS SOURCE_DAY,
       COUNT(*)                                                       AS EVENTS,
       ROUND(100 * COUNT_IF(MCC IS NULL) / COUNT(*), 2)               AS PCT_MCC_NULL,
       MIN(EVENT_TS)                                                  AS MIN_TS,
       MAX(EVENT_TS)                                                  AS MAX_TS,
       COUNT_IF(EVENT_TS IS NULL)                                     AS TS_UNPARSEABLE,
       COUNT_IF(AMOUNT IS NULL)                                       AS AMOUNT_UNPARSEABLE
FROM FINCORE_CORE.CARDS.CARD_EVENTS
GROUP BY 1 ORDER BY 1;

/* ===== Skip Test answers =====
Q1. Section 2's recursive FLATTEN with PATH, TYPEOF and COUNT(*).
Q2. SELECT e.V:event_id::STRING, e.V:card.network::STRING, e.V:merchant.location.city::STRING,
           e.V:merchant.location.geo.lat::FLOAT, r.VALUE:rule_id::STRING
    FROM t e, LATERAL FLATTEN(INPUT => e.V:risk.rules_triggered) r;
Q3. FLATTEN(..., OUTER => TRUE) and WHERE r.VALUE IS NULL  (or COUNT_IF(ARRAY_SIZE(...) = 0)).
Q4. ::NUMBER fails the whole query on a bad value (e.g. "N/A"); TRY_TO_NUMBER returns NULL for that row.
    Use TRY_ in views over raw data so one bad record can't break every dashboard, then COUNT the NULLs
    in a data-quality check so bad values are still seen.
*/
