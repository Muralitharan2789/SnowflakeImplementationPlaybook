/* =====================================================================================
   LESSON 01: SETUP AND COST SAFETY
   Read first: 01-setup.md

   THE PROBLEM
     AI features cost money per use, and an assistant needs data to work with. We want a
     separate place to practise, with a spending limit, before we call any model.

   WHAT THIS FILE BUILDS

     BREWNEST_DB
       |-- APP      shop data: customers, products, orders, support tickets
       |-- RAG      documents, chunks, and the search service (Part B)
       |-- AGENTS   agents and their tools (Part C)
     BREWNEST_WH        one small warehouse that switches itself off
     BREWNEST_MONITOR   stops the warehouse after 5 credits a month
     BREWNEST_ADMIN     the role that builds everything
     BREWNEST_SUPPORT   the role that only uses the assistant

   HOW TO USE THIS FILE
     Run it top to bottom, one step at a time. It is safe to run again: running STEP 4
     again also refreshes the dates, so orders look recent.
   ===================================================================================== */


/* -------------------------------------------------------------------------------------
   STEP 1: ROLES, WAREHOUSE, DATABASE
   ACCOUNTADMIN is needed only here. After this step we switch to our own role.
   ------------------------------------------------------------------------------------- */
USE ROLE ACCOUNTADMIN;

CREATE ROLE IF NOT EXISTS BREWNEST_ADMIN   COMMENT = 'Builds the BrewNest tutorial objects';
CREATE ROLE IF NOT EXISTS BREWNEST_SUPPORT COMMENT = 'Uses the BrewNest assistant, builds nothing';

-- Let the admin role do everything the support role can do, and let SYSADMIN manage both.
GRANT ROLE BREWNEST_SUPPORT TO ROLE BREWNEST_ADMIN;
GRANT ROLE BREWNEST_ADMIN   TO ROLE SYSADMIN;

-- Give both roles to you, so you can switch between them.
SET MY_USER = '"' || CURRENT_USER() || '"';
GRANT ROLE BREWNEST_ADMIN   TO USER IDENTIFIER($MY_USER);
GRANT ROLE BREWNEST_SUPPORT TO USER IDENTIFIER($MY_USER);

CREATE WAREHOUSE IF NOT EXISTS BREWNEST_WH
  WAREHOUSE_SIZE = XSMALL
  AUTO_SUSPEND = 60               -- switch off after 60 seconds without work
  AUTO_RESUME = TRUE
  INITIALLY_SUSPENDED = TRUE;

-- The monitor counts WAREHOUSE credits only. It does not count AI credits (see the guide).
CREATE RESOURCE MONITOR IF NOT EXISTS BREWNEST_MONITOR
  WITH CREDIT_QUOTA = 5 FREQUENCY = MONTHLY START_TIMESTAMP = IMMEDIATELY
  TRIGGERS ON 80 PERCENT DO NOTIFY
           ON 100 PERCENT DO SUSPEND;
ALTER WAREHOUSE BREWNEST_WH SET RESOURCE_MONITOR = BREWNEST_MONITOR;

GRANT USAGE, OPERATE ON WAREHOUSE BREWNEST_WH TO ROLE BREWNEST_ADMIN;
GRANT USAGE          ON WAREHOUSE BREWNEST_WH TO ROLE BREWNEST_SUPPORT;

CREATE DATABASE IF NOT EXISTS BREWNEST_DB COMMENT = 'BrewNest AI assistant tutorial';
GRANT OWNERSHIP ON DATABASE BREWNEST_DB TO ROLE BREWNEST_ADMIN COPY CURRENT GRANTS;
-- Also hand over every schema that already exists: PUBLIC (created with the database, so owned by
-- ACCOUNTADMIN) and any schema a previous run created as ACCOUNTADMIN. IF NOT EXISTS in STEP 3 would skip
-- those, and CREATE TABLE would then fail with "Insufficient privileges" for BREWNEST_ADMIN.
GRANT OWNERSHIP ON ALL SCHEMAS IN DATABASE BREWNEST_DB TO ROLE BREWNEST_ADMIN COPY CURRENT GRANTS;
-- Still failing on a rerun? Tables from an earlier ACCOUNTADMIN run can be handed over the same way:
-- GRANT OWNERSHIP ON ALL TABLES IN DATABASE BREWNEST_DB TO ROLE BREWNEST_ADMIN COPY CURRENT GRANTS;

-- BREWNEST_SUPPORT can see every schema, also the ones added later (FINAL in Lesson 25, COST in Lesson 24).
-- Future grants at database level need MANAGE GRANTS, which is why this sits in the ACCOUNTADMIN step.
GRANT USAGE ON FUTURE SCHEMAS IN DATABASE BREWNEST_DB TO ROLE BREWNEST_SUPPORT;

-- Permission to call Snowflake AI features. Most accounts give this to everyone already.
GRANT DATABASE ROLE SNOWFLAKE.CORTEX_USER TO ROLE BREWNEST_ADMIN;
GRANT DATABASE ROLE SNOWFLAKE.CORTEX_USER TO ROLE BREWNEST_SUPPORT;

-- Permission to run scheduled jobs (Lesson 4) and agent evaluations (Lesson 22).
GRANT EXECUTE TASK ON ACCOUNT TO ROLE BREWNEST_ADMIN;


/* -------------------------------------------------------------------------------------
   STEP 2: CAN YOUR REGION USE THE MODELS?
   Not every model runs in every region. "Cross-region inference" lets Snowflake send a
   request to a region that has the model. Look at the current value first.
   ------------------------------------------------------------------------------------- */
SELECT CURRENT_REGION() AS MY_REGION, CURRENT_VERSION() AS MY_VERSION;
SHOW PARAMETERS LIKE 'CORTEX_ENABLED_CROSS_REGION' IN ACCOUNT;

-- If the value is DISABLED and STEP 5 says a model is not available, uncomment the next line.
-- WARNING: it changes the whole account, and your prompts may be processed in another region.
-- In a company account, ask your administrator first.
-- ALTER ACCOUNT SET CORTEX_ENABLED_CROSS_REGION = 'ANY_REGION';


/* -------------------------------------------------------------------------------------
   STEP 3: SCHEMAS
   ------------------------------------------------------------------------------------- */
USE ROLE BREWNEST_ADMIN;
USE WAREHOUSE BREWNEST_WH;
USE DATABASE BREWNEST_DB;

CREATE SCHEMA IF NOT EXISTS BREWNEST_DB.APP;
CREATE SCHEMA IF NOT EXISTS BREWNEST_DB.RAG;
CREATE SCHEMA IF NOT EXISTS BREWNEST_DB.AGENTS;

GRANT USAGE ON DATABASE BREWNEST_DB TO ROLE BREWNEST_SUPPORT;
GRANT USAGE ON ALL SCHEMAS IN DATABASE BREWNEST_DB TO ROLE BREWNEST_SUPPORT;


/* -------------------------------------------------------------------------------------
   STEP 4: SHOP DATA
   All people, emails and phone numbers here are invented.
   Dates are counted back from today, so the data always looks recent.
   ------------------------------------------------------------------------------------- */
USE SCHEMA BREWNEST_DB.APP;

CREATE OR REPLACE TABLE BREWNEST_DB.APP.CUSTOMERS (
  CUSTOMER_ID VARCHAR, FULL_NAME VARCHAR, EMAIL VARCHAR, PHONE VARCHAR, STATE VARCHAR
);
INSERT INTO BREWNEST_DB.APP.CUSTOMERS VALUES
  ('C-100', 'Maya Chen',   'maya.chen@example.com',   '555-0101', 'Oregon'),
  ('C-101', 'Omar Haddad', 'omar.haddad@example.com', '555-0102', 'Texas'),
  ('C-102', 'Priya Nair',  'priya.nair@example.com',  '555-0103', 'New York'),
  ('C-103', 'Lucas Meyer', 'lucas.meyer@example.com', '555-0104', 'Ohio'),
  ('C-104', 'Ana Souza',   'ana.souza@example.com',   '555-0105', 'Florida');

CREATE OR REPLACE TABLE BREWNEST_DB.APP.PRODUCTS (
  PRODUCT_ID VARCHAR, PRODUCT_NAME VARCHAR, CATEGORY VARCHAR, PRICE NUMBER(8,2)
);
INSERT INTO BREWNEST_DB.APP.PRODUCTS VALUES
  ('P-01', 'BrewNest Solo',        'Coffee machines',  79.00),
  ('P-02', 'BrewNest Duo',         'Coffee machines', 249.00),
  ('P-03', 'BrewNest Barista Pro', 'Coffee machines', 599.00),
  ('P-04', 'Nest Grinder',         'Grinders',        129.00),
  ('P-05', 'Milk Frother',         'Accessories',      49.00),
  ('P-06', 'Descaling Kit',        'Consumables',      15.00);

CREATE OR REPLACE TABLE BREWNEST_DB.APP.ORDERS (
  ORDER_ID VARCHAR, CUSTOMER_ID VARCHAR, PRODUCT_ID VARCHAR, QUANTITY NUMBER,
  ORDER_DATE DATE, DELIVERED_DATE DATE, STATUS VARCHAR
);
INSERT INTO BREWNEST_DB.APP.ORDERS
SELECT COLUMN1, COLUMN2, COLUMN3, COLUMN4,
       DATEADD(DAY, -COLUMN5, CURRENT_DATE()),
       DATEADD(DAY, -COLUMN6, CURRENT_DATE()),       -- NULL days stay NULL: not delivered yet
       COLUMN7
FROM VALUES
  -- order,   customer, product, qty, ordered N days ago, delivered N days ago, status
  ('O-5001', 'C-100', 'P-02', 1,  16,  12,   'DELIVERED'),   -- can still be returned
  ('O-5002', 'C-100', 'P-04', 1,  45,  41,   'DELIVERED'),   -- return window over, warranty valid
  ('O-5003', 'C-101', 'P-03', 1,  24,  20,   'DELIVERED'),   -- belongs to another customer
  ('O-5004', 'C-100', 'P-06', 2,   2, NULL,  'SHIPPED'),
  ('O-5005', 'C-102', 'P-01', 1, 806, 800,   'DELIVERED'),   -- warranty is over
  ('O-5006', 'C-102', 'P-05', 1,  38,  35,   'DELIVERED'),
  ('O-5007', 'C-103', 'P-02', 1, 204, 200,   'DELIVERED'),
  ('O-5008', 'C-103', 'P-06', 1,  12,   8,   'DELIVERED'),
  ('O-5009', 'C-104', 'P-03', 1,   1, NULL,  'PROCESSING'),
  ('O-5010', 'C-104', 'P-04', 1, 405, 400,   'DELIVERED'),   -- grinder, 12 month warranty is over
  ('O-5011', 'C-101', 'P-05', 2,  70,  66,   'RETURNED'),
  ('O-5012', 'C-104', 'P-01', 1,  60,  56,   'RETURNED'),
  ('O-5013', 'C-102', 'P-02', 1,  95,  90,   'DELIVERED'),
  ('O-5014', 'C-103', 'P-01', 3,  33,  29,   'DELIVERED');

CREATE OR REPLACE TABLE BREWNEST_DB.APP.TICKETS (
  TICKET_ID VARCHAR, CUSTOMER_ID VARCHAR, CREATED_AT TIMESTAMP_NTZ, BODY VARCHAR
);
INSERT INTO BREWNEST_DB.APP.TICKETS
SELECT COLUMN1, COLUMN2, DATEADD(HOUR, -COLUMN3, CURRENT_TIMESTAMP())::TIMESTAMP_NTZ, COLUMN4
FROM VALUES
  ('T-01', 'C-100',   5, 'My Duo shows E-27 and the coffee comes out very slowly. I bought it two weeks ago. Please help.'),
  ('T-02', 'C-101',   9, 'I returned two milk frothers a month ago and I still have no refund. This is the third time I write. Very disappointed. Call me on 555-0102.'),
  ('T-03', 'C-102',  14, 'Do you ship to Canada? I want to send a Solo to my sister.'),
  ('T-04', 'C-103',  20, 'The descaling kit works great, my coffee tastes like new again. Thank you!'),
  ('T-05', 'C-104',  26, 'Please change the delivery address for O-5009 to 48 Palm Street, Tampa, FL 33602. My name is Ana Souza.'),
  ('T-06', 'C-102',  31, 'The app says my parcel was delivered but there is nothing at my door. My neighbour has not seen it either.'),
  ('T-07', 'C-100',  40, 'Can I return my grinder? It is too loud for my small kitchen.'),
  ('T-08', 'C-103',  52, 'My Duo smells like burning plastic when it heats up. Is it safe to use?'),
  ('T-09', 'C-104',  60, 'I love the grinder but delivery took nine days instead of five.'),
  ('T-10', 'C-101',  75, 'You charged my card twice for the Barista Pro. My email is omar.haddad@example.com, please refund one payment.'),
  ('T-11', 'C-102',  90, 'How often should I descale? We have very hard water here.'),
  ('T-12', 'C-103', 100, 'I want to buy ten machines for our office. Do you give a business discount?');


/* -------------------------------------------------------------------------------------
   STEP 5: CHECK IT
   ------------------------------------------------------------------------------------- */
SELECT 'CUSTOMERS' AS TABLE_NAME, COUNT(*) AS ROWS_FOUND FROM BREWNEST_DB.APP.CUSTOMERS
UNION ALL SELECT 'PRODUCTS', COUNT(*) FROM BREWNEST_DB.APP.PRODUCTS
UNION ALL SELECT 'ORDERS',   COUNT(*) FROM BREWNEST_DB.APP.ORDERS
UNION ALL SELECT 'TICKETS',  COUNT(*) FROM BREWNEST_DB.APP.TICKETS;
-- Expected: 5, 6, 14, 12

-- Your first AI call. A short answer means your account and region are ready.
SELECT AI_COMPLETE('claude-haiku-4-5', 'Say hello to BrewNest in five words.') AS FIRST_ANSWER;
