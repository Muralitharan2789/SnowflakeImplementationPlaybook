/* =====================================================================================================
   F07 · 01_lab.sql : Nested JSON card events. Run 00_source_drop.sql first.
   ===================================================================================================== */
USE ROLE SYSADMIN;
USE WAREHOUSE FC_TRANSFORM_WH;


/* =====================================================================================================
   SECTION 1: Land the raw events (you know this pattern from F06)
   ===================================================================================================== */
CREATE OR REPLACE TABLE FINCORE_RAW.CARDS.CARD_EVENTS_RAW (
  V VARIANT, _SOURCE_FILE STRING, _SOURCE_ROW NUMBER, _LOADED_AT TIMESTAMP_LTZ);

COPY INTO FINCORE_RAW.CARDS.CARD_EVENTS_RAW (V, _SOURCE_FILE, _SOURCE_ROW, _LOADED_AT)
FROM (SELECT $1, METADATA$FILENAME, METADATA$FILE_ROW_NUMBER, CURRENT_TIMESTAMP()
      FROM @FINCORE_RAW.LANDING.SOURCE_DROP/cards/card_events/)
FILE_FORMAT = (FORMAT_NAME = 'FINCORE_RAW.LANDING.FF_JSON');

SELECT V FROM FINCORE_RAW.CARDS.CARD_EVENTS_RAW LIMIT 3;    -- click a cell in Snowsight to see the tree


/* =====================================================================================================
   SECTION 2: Discover the structure with a query
   -----------------------------------------------------------------------------------------------------
   NOTE: FLATTEN turns an object or array into rows. RECURSIVE => TRUE walks every level. PATH is the
   full path, TYPEOF tells you the type. Run on a sample: no need to scan everything to learn the shape.
   ===================================================================================================== */
SELECT f.PATH,
       TYPEOF(f.VALUE)  AS JSON_TYPE,
       COUNT(*)         AS OCCURRENCES
FROM (SELECT V FROM FINCORE_RAW.CARDS.CARD_EVENTS_RAW SAMPLE (10000 ROWS)) s,
     LATERAL FLATTEN(INPUT => s.V, RECURSIVE => TRUE) f
WHERE TYPEOF(f.VALUE) NOT IN ('OBJECT')            -- show leaves and arrays, not containers
GROUP BY 1, 2
ORDER BY 1;
-- Notice: array items show up as risk.rules_triggered[0].rule_id, [1], [2]. And "wallet.type" appears in
-- only ~30% of events.


/* =====================================================================================================
   SECTION 3: Path notation and casting
   ===================================================================================================== */
SELECT V:event_id::STRING                            AS EVENT_ID,
       V:event_ts::TIMESTAMP_TZ                      AS EVENT_TS,
       V:card.network                                AS NETWORK_NO_CAST,     -- comes back with quotes: it's still a VARIANT
       V:card.network::STRING                        AS NETWORK,
       V:merchant.location.geo.lat::FLOAT            AS LAT,
       V['merchant']['location']['city']::STRING     AS CITY_BRACKETS,       -- bracket notation, same thing
       V:wallet.type::STRING                         AS WALLET_TYPE,         -- NULL when the key is missing
       V:Card.network::STRING                        AS TYPO_RETURNS_NULL    -- paths are case-sensitive
FROM FINCORE_RAW.CARDS.CARD_EVENTS_RAW
LIMIT 10;

-- YOUR TURN 1: create view FINCORE_CORE.CARDS.CARD_EVENTS with one row per event and these columns:
--   EVENT_ID, EVENT_TS (TIMESTAMP_TZ), EVENT_DATE, DECISION, CARD_ID, CARD_LAST4, NETWORK, CUSTOMER_ID (NUMBER),
--   MERCHANT_ID, MERCHANT_NAME, MCC, CITY, COUNTRY, LAT, LON, AMOUNT (NUMBER(18,2)), CURRENCY, RISK_SCORE (INT),
--   RULES_COUNT (ARRAY_SIZE of the rules array), WALLET_TYPE, _SOURCE_FILE



/* =====================================================================================================
   SECTION 4: Arrays: one row per rule
   ===================================================================================================== */
-- FLATTEN the rules array. Each output row has VALUE (the array item), INDEX (its position) and more.
SELECT V:event_id::STRING     AS EVENT_ID,
       r.INDEX                AS RULE_POSITION,
       r.VALUE:rule_id::STRING  AS RULE_ID,
       r.VALUE:severity::STRING AS SEVERITY
FROM FINCORE_RAW.CARDS.CARD_EVENTS_RAW e,
     LATERAL FLATTEN(INPUT => e.V:risk.rules_triggered) r
LIMIT 20;

-- How many rows does that give, compared with the number of events? Where did the other events go?
SELECT (SELECT COUNT(*) FROM FINCORE_RAW.CARDS.CARD_EVENTS_RAW) AS EVENTS,
       (SELECT COUNT(*) FROM FINCORE_RAW.CARDS.CARD_EVENTS_RAW e,
               LATERAL FLATTEN(INPUT => e.V:risk.rules_triggered) r) AS RULE_ROWS;

-- YOUR TURN 2: create view FINCORE_CORE.CARDS.CARD_EVENT_RULES: one row per triggered rule with
--   EVENT_ID, EVENT_TS, CARD_ID, RULE_POSITION, RULE_ID, SEVERITY, DESCRIPTION, RISK_SCORE



-- YOUR TURN 3: count the events with NO triggered rules, using FLATTEN with OUTER => TRUE
--   (rows for empty arrays come back with VALUE = NULL). Check it against COUNT_IF(ARRAY_SIZE(...) = 0).



-- Next: 02_break_fix.sql
