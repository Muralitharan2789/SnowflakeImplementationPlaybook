/* =====================================================================================
   LESSON 11: ASK DATA IN ENGLISH
   Read first: 11-ask-data.md

     "Which product sells best?" --> Cortex Analyst + SHOP_ANALYTICS --> SQL --> result
   ===================================================================================== */
USE ROLE BREWNEST_ADMIN;
USE WAREHOUSE BREWNEST_WH;
USE SCHEMA BREWNEST_DB.APP;


/* -------------------------------------------------------------------------------------
   STEP 1: PREPARE ONE CLEAR NUMBER
   ORDER_VALUE is quantity x price. We calculate it once, here, so nobody has to guess.
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE VIEW BREWNEST_DB.APP.ORDERS_PRICED AS
SELECT O.*, O.QUANTITY * P.PRICE AS ORDER_VALUE
FROM BREWNEST_DB.APP.ORDERS O JOIN BREWNEST_DB.APP.PRODUCTS P USING (PRODUCT_ID);


/* -------------------------------------------------------------------------------------
   STEP 2: DESCRIBE THE DATA IN A SEMANTIC VIEW
     TABLES         which tables, and what they are called in normal language
     RELATIONSHIPS  how they connect
     FACTS          numbers in one row
     DIMENSIONS     things to group or filter by
     METRICS        calculations over many rows, with ONE agreed definition
   The order of these parts is fixed.
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE SEMANTIC VIEW BREWNEST_DB.APP.SHOP_ANALYTICS

  TABLES (
    orders AS BREWNEST_DB.APP.ORDERS_PRICED PRIMARY KEY (ORDER_ID)
      WITH SYNONYMS ('sales', 'purchases') COMMENT = 'One row for each order',
    customers AS BREWNEST_DB.APP.CUSTOMERS PRIMARY KEY (CUSTOMER_ID)
      COMMENT = 'People who bought something',
    products AS BREWNEST_DB.APP.PRODUCTS PRIMARY KEY (PRODUCT_ID)
      COMMENT = 'Everything BrewNest sells'
  )

  RELATIONSHIPS (
    orders_to_customers AS orders (CUSTOMER_ID) REFERENCES customers,
    orders_to_products  AS orders (PRODUCT_ID)  REFERENCES products
  )

  FACTS (
    orders.order_amount AS ORDER_VALUE COMMENT = 'Value of the order in US dollars'
  )

  DIMENSIONS (
    orders.ordered_on AS ORDER_DATE COMMENT = 'Day the customer ordered',
    orders.order_status AS STATUS WITH SYNONYMS = ('state of the order')
      COMMENT = 'PROCESSING, SHIPPED, DELIVERED or RETURNED',
    customers.customer_state AS STATE COMMENT = 'US state where the customer lives',
    products.product AS PRODUCT_NAME WITH SYNONYMS = ('item', 'machine') COMMENT = 'Product name',
    products.product_type AS CATEGORY COMMENT = 'Coffee machines, Grinders, Accessories or Consumables'
  )

  METRICS (
    orders.order_count AS COUNT(ORDER_ID) COMMENT = 'Number of orders, with returned orders',
    orders.revenue AS SUM(IFF(STATUS = 'RETURNED', 0, ORDER_VALUE)) WITH SYNONYMS = ('turnover', 'sales value')
      COMMENT = 'Money from orders in US dollars, without returned orders',
    orders.return_rate AS COUNT_IF(STATUS = 'RETURNED') / NULLIF(COUNT(ORDER_ID), 0)
      COMMENT = 'Part of all orders that was returned, from 0 to 1'
  )

  COMMENT = 'BrewNest orders, customers and products'

  AI_SQL_GENERATION 'Show money with two decimals. If the question gives no period, use all orders.'

  AI_VERIFIED_QUERIES (
    returned_orders AS (
      QUESTION 'How many orders were returned?'
      SQL 'SELECT COUNT(*) AS returned_orders FROM orders WHERE order_status = ''RETURNED'''
    )
  );


/* -------------------------------------------------------------------------------------
   STEP 3: USE THE DEFINITIONS IN SQL
   No JOIN and no formula: the semantic view knows both.
   ------------------------------------------------------------------------------------- */
SELECT * FROM SEMANTIC_VIEW(
  BREWNEST_DB.APP.SHOP_ANALYTICS
  DIMENSIONS products.product
  METRICS orders.revenue, orders.order_count
) ORDER BY REVENUE DESC;

SELECT * FROM SEMANTIC_VIEW(BREWNEST_DB.APP.SHOP_ANALYTICS METRICS orders.order_count, orders.return_rate);
-- Expected: 14 orders, and a return rate of about 0.143 (2 of 14).


/* -------------------------------------------------------------------------------------
   STEP 4: ASK IN ENGLISH
   In Snowsight: AI & ML > Cortex Analyst > BREWNEST_DB.APP.SHOP_ANALYTICS. Ask these:
     1. How many orders were returned?          (uses our verified query; answer 2)
     2. Which product brings the most revenue?
     3. Show revenue by customer state.
     4. What will we sell next year?            (it should not invent a number)
   Open the SQL under each answer. Then check answer 2 with your own SQL:
   ------------------------------------------------------------------------------------- */
SELECT P.PRODUCT_NAME, SUM(O.ORDER_VALUE) AS REVENUE
FROM BREWNEST_DB.APP.ORDERS_PRICED O JOIN BREWNEST_DB.APP.PRODUCTS P USING (PRODUCT_ID)
WHERE O.STATUS <> 'RETURNED'
GROUP BY 1 ORDER BY 2 DESC;
-- Expected: Barista Pro first, with 1198.00
