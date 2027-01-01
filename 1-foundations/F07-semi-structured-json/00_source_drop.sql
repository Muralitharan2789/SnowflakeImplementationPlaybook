/* =====================================================================================================
   F07 · 00_source_drop.sql : the card processor drops nested JSON events (run this FIRST)
   -----------------------------------------------------------------------------------------------------
   200,000 card authorization events for 2026-12-24 as NDJSON (gzip) in
   @FINCORE_RAW.LANDING.SOURCE_DROP/cards/card_events/2026-12-24/
   Shape (3 levels deep, with an array and optional fields):
     { event_id, event_ts, event_type, decision,
       card:     { card_id, last4, network, customer_id },
       merchant: { merchant_id, name, mcc, location: { city, country, geo: { lat, lon } } },
       amount:   { value, currency },
       risk:     { score, rules_triggered: [ { rule_id, severity, description }, ... ] },   -- 0 to 3 rules
       wallet:   { type }                                                                  -- only ~30% of events }
   ===================================================================================================== */
USE ROLE SYSADMIN;
USE WAREHOUSE FC_LOAD_WH;

REMOVE @FINCORE_RAW.LANDING.SOURCE_DROP/cards/card_events/2026-12-24/;

COPY INTO @FINCORE_RAW.LANDING.SOURCE_DROP/cards/card_events/2026-12-24/events_
FROM (
  WITH g AS (
    SELECT UNIFORM(1, 5000000, RANDOM())                AS R_CARD,
           UNIFORM(1, 1000000, RANDOM())                AS R_CUST,
           UNIFORM(0, 2, RANDOM())                      AS R_NET,
           UNIFORM(1, 20000, RANDOM())                  AS R_MERCH,
           UNIFORM(0, 9, RANDOM())                      AS R_MCC,
           UNIFORM(0, 19, RANDOM())                     AS R_CITY,
           UNIFORM(8::FLOAT, 30::FLOAT, RANDOM())       AS R_LAT,
           UNIFORM(70::FLOAT, 90::FLOAT, RANDOM())      AS R_LON,
           UNIFORM(50::FLOAT, 200000::FLOAT, RANDOM())  AS R_AMT,
           UNIFORM(0, 100, RANDOM())                    AS R_SCORE,
           UNIFORM(1, 100, RANDOM())                    AS R_GEO,
           UNIFORM(1, 100, RANDOM())                    AS R_VEL,
           UNIFORM(1, 100, RANDOM())                    AS R_DEC,
           UNIFORM(1, 100, RANDOM())                    AS R_WAL,
           UNIFORM(0, 2, RANDOM())                      AS R_WT,
           UNIFORM(0, 86399, RANDOM())                  AS R_SEC
    FROM TABLE(GENERATOR(ROWCOUNT => 200000))
  )
  SELECT OBJECT_CONSTRUCT(
    'event_id',   UUID_STRING(),
    'event_ts',   TO_CHAR(DATEADD(second, R_SEC, '2026-12-24 00:00:00'::TIMESTAMP_NTZ), 'YYYY-MM-DD"T"HH24:MI:SS"Z"'),
    'event_type', 'AUTHORIZATION',
    'decision',   IFF(R_DEC <= 95, 'APPROVED', 'DECLINED'),
    'card', OBJECT_CONSTRUCT(
        'card_id',     'C' || LPAD(R_CARD::STRING, 8, '0'),
        'last4',       LPAD(MOD(R_CARD * 7919, 10000)::STRING, 4, '0'),
        'network',     ARRAY_CONSTRUCT('VISA', 'MASTERCARD', 'RUPAY')[R_NET]::STRING,
        'customer_id', R_CUST),
    'merchant', OBJECT_CONSTRUCT(
        'merchant_id', 'M' || R_MERCH::STRING,
        'name',        'Merchant ' || R_MERCH::STRING,
        'mcc',         ARRAY_CONSTRUCT('5411','5541','4511','5812','4900','5732','8062','8220','7832','4829')[R_MCC]::STRING,
        'location', OBJECT_CONSTRUCT(
            'city',    ARRAY_CONSTRUCT('Delhi','Chandigarh','Jaipur','Lucknow','Chennai','Bengaluru','Hyderabad','Kochi',
                                       'Kolkata','Bhubaneswar','Patna','Guwahati','Mumbai','Pune','Ahmedabad','Surat',
                                       'Nagpur','Bhopal','Indore','Raipur')[R_CITY]::STRING,
            'country', 'IN',
            'geo',     OBJECT_CONSTRUCT('lat', ROUND(R_LAT, 4), 'lon', ROUND(R_LON, 4)))),
    'amount', OBJECT_CONSTRUCT('value', ROUND(R_AMT, 2), 'currency', 'INR'),
    'risk', OBJECT_CONSTRUCT(
        'score', R_SCORE,
        'rules_triggered', ARRAY_CONSTRUCT_COMPACT(        -- NULLs are dropped, so the array has 0-3 items
            IFF(R_SCORE > 70, OBJECT_CONSTRUCT('rule_id','R101','severity','HIGH','description','Unusual amount for card'), NULL),
            IFF(R_GEO <= 10,  OBJECT_CONSTRUCT('rule_id','R205','severity','MEDIUM','description','New merchant location'), NULL),
            IFF(R_VEL <= 5,   OBJECT_CONSTRUCT('rule_id','R310','severity','LOW','description','High transaction velocity'), NULL))),
    'wallet', IFF(R_WAL <= 30, OBJECT_CONSTRUCT('type', ARRAY_CONSTRUCT('APPLE_PAY','GOOGLE_PAY','SAMSUNG_PAY')[R_WT]::STRING), NULL)
    -- OBJECT_CONSTRUCT leaves out keys whose value is NULL, so ~70% of events have no "wallet" key at all
  )
  FROM g
)
FILE_FORMAT = (TYPE = JSON COMPRESSION = GZIP);

LIST @FINCORE_RAW.LANDING.SOURCE_DROP/cards/card_events/;
