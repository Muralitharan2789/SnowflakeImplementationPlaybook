/* =====================================================================================================
   F07 · 02_break_fix.sql : "The card processor upgraded overnight"
   -----------------------------------------------------------------------------------------------------
   Today's file (20,000 events for 2026-12-25) comes from the upgraded processor. Nobody sent a change notice.
   The load "succeeded". The fraud dashboard shows odd numbers.

   CHALLENGE (35 min):
     1. Run the setup + load. Then, using only queries, find every way today's events differ from
        yesterday's. (Section 2 of the lab gives you a head start. Compare by _SOURCE_FILE date.)
     2. Fix CARD_EVENTS (and CARD_EVENT_RULES if needed) so old AND new events come out correct and typed.
        Don't change the raw data.
     3. Write a "drift check" query: one row per source day with null rate of MCC, min/max EVENT_TS,
        and the count of rows where AMOUNT failed to cast. You can turn this into a scheduled rule in the
        data quality lesson (01-metadata-driven-data-quality).
   ===================================================================================================== */
USE ROLE SYSADMIN;
USE WAREHOUSE FC_LOAD_WH;

-- ------------------------------ setup: the upgraded processor's file (don't read, just run) ------------------------------
REMOVE @FINCORE_RAW.LANDING.SOURCE_DROP/cards/card_events/2026-12-25/;
COPY INTO @FINCORE_RAW.LANDING.SOURCE_DROP/cards/card_events/2026-12-25/events_
FROM (
  WITH g AS (
    SELECT UNIFORM(1, 5000000, RANDOM()) AS R_CARD, UNIFORM(1, 1000000, RANDOM()) AS R_CUST, UNIFORM(0, 2, RANDOM()) AS R_NET,
           UNIFORM(1, 20000, RANDOM()) AS R_MERCH, UNIFORM(0, 9, RANDOM()) AS R_MCC, UNIFORM(0, 19, RANDOM()) AS R_CITY,
           UNIFORM(8::FLOAT, 30::FLOAT, RANDOM()) AS R_LAT, UNIFORM(70::FLOAT, 90::FLOAT, RANDOM()) AS R_LON,
           UNIFORM(50::FLOAT, 200000::FLOAT, RANDOM()) AS R_AMT, UNIFORM(0, 100, RANDOM()) AS R_SCORE,
           UNIFORM(1, 100, RANDOM()) AS R_GEO, UNIFORM(1, 100, RANDOM()) AS R_VEL, UNIFORM(1, 100, RANDOM()) AS R_DEC,
           UNIFORM(1, 100, RANDOM()) AS R_WAL, UNIFORM(0, 2, RANDOM()) AS R_WT, UNIFORM(0, 86399, RANDOM()) AS R_SEC
    FROM TABLE(GENERATOR(ROWCOUNT => 20000))
  )
  SELECT OBJECT_CONSTRUCT(
    'event_id',   UUID_STRING(),
    'event_ts',   DATE_PART(epoch_millisecond, DATEADD(second, R_SEC, '2026-12-25 00:00:00'::TIMESTAMP_NTZ)),
    'event_type', 'AUTHORIZATION',
    'decision',   IFF(R_DEC <= 95, 'APPROVED', 'DECLINED'),
    'card', OBJECT_CONSTRUCT('card_id', 'C' || LPAD(R_CARD::STRING, 8, '0'), 'last4', LPAD(MOD(R_CARD * 7919, 10000)::STRING, 4, '0'),
                             'network', ARRAY_CONSTRUCT('VISA', 'MASTERCARD', 'RUPAY')[R_NET]::STRING, 'customer_id', R_CUST),
    'merchant', OBJECT_CONSTRUCT('merchant_id', 'M' || R_MERCH::STRING, 'name', 'Merchant ' || R_MERCH::STRING,
        'category_code', ARRAY_CONSTRUCT('5411','5541','4511','5812','4900','5732','8062','8220','7832','4829')[R_MCC]::STRING,
        'location', OBJECT_CONSTRUCT('city', ARRAY_CONSTRUCT('Delhi','Chandigarh','Jaipur','Lucknow','Chennai','Bengaluru','Hyderabad','Kochi',
                                       'Kolkata','Bhubaneswar','Patna','Guwahati','Mumbai','Pune','Ahmedabad','Surat',
                                       'Nagpur','Bhopal','Indore','Raipur')[R_CITY]::STRING,
                                     'country', 'IN', 'geo', OBJECT_CONSTRUCT('lat', ROUND(R_LAT, 4), 'lon', ROUND(R_LON, 4)))),
    'amount', OBJECT_CONSTRUCT('value', TO_CHAR(ROUND(R_AMT, 2), 'FM999999990.00'), 'currency', 'INR'),
    'risk', OBJECT_CONSTRUCT('score', R_SCORE, 'rules_triggered', ARRAY_CONSTRUCT_COMPACT(
            IFF(R_SCORE > 70, OBJECT_CONSTRUCT('rule_id','R101','severity','HIGH','description','Unusual amount for card'), NULL),
            IFF(R_GEO <= 10,  OBJECT_CONSTRUCT('rule_id','R205','severity','MEDIUM','description','New merchant location'), NULL),
            IFF(R_VEL <= 5,   OBJECT_CONSTRUCT('rule_id','R310','severity','LOW','description','High transaction velocity'), NULL))),
    'wallet', IFF(R_WAL <= 30, OBJECT_CONSTRUCT('type', ARRAY_CONSTRUCT('APPLE_PAY','GOOGLE_PAY','SAMSUNG_PAY')[R_WT]::STRING), NULL)
  )
  FROM g
)
FILE_FORMAT = (TYPE = JSON COMPRESSION = GZIP);

-- ------------------------------ the nightly load (unchanged) ------------------------------
COPY INTO FINCORE_RAW.CARDS.CARD_EVENTS_RAW (V, _SOURCE_FILE, _SOURCE_ROW, _LOADED_AT)
FROM (SELECT $1, METADATA$FILENAME, METADATA$FILE_ROW_NUMBER, CURRENT_TIMESTAMP()
      FROM @FINCORE_RAW.LANDING.SOURCE_DROP/cards/card_events/)
FILE_FORMAT = (FORMAT_NAME = 'FINCORE_RAW.LANDING.FF_JSON');
-- ------------------------------------------------------------------------------------------

USE WAREHOUSE FC_TRANSFORM_WH;
-- 1. Investigate here. Start with: SELECT * FROM FINCORE_CORE.CARDS.CARD_EVENTS WHERE _SOURCE_FILE ILIKE '%2026-12-25%' LIMIT 20;



-- 2. Fixed views here (CREATE OR REPLACE VIEW ...)



-- 3. Drift check query here
